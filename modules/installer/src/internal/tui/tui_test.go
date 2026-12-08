package tui

import (
	"context"
	"errors"
	"os"
	"os/exec"
	"path/filepath"
	"reflect"
	"strings"
	"testing"
	"time"

	tea "github.com/charmbracelet/bubbletea"

	"sunflake/installer/internal/engine"
	"sunflake/installer/internal/hosts"
	"sunflake/installer/internal/lsblk"
)

const (
	luksSecret  = "luks-secret-value"
	rootSecret  = "root-secret-value"
	userSecret  = "user-secret-value"
	wipeConfirm = "WIPE /dev/nvme0n1"
)

// fakeExec records the commands the UI ran on the terminal, without running
// anything. With hold set a command never finishes, so a test can look at
// the UI while the engine "runs"; otherwise it ends at once with err.
type fakeExec struct {
	calls [][]string
	err   error
	hold  bool
}

func (f *fakeExec) exec(cmd *exec.Cmd, done tea.ExecCallback) tea.Cmd {
	argv := append([]string(nil), cmd.Args...)
	f.calls = append(f.calls, argv)
	return func() tea.Msg {
		if f.hold {
			return nil
		}
		return done(f.err)
	}
}

func newTestModel(t *testing.T) (model, *fakeExec) {
	t.Helper()
	table := &hosts.Table{PrivateInputs: []string{"buddybox"}, Hosts: map[string]*hosts.Host{"tower": {
		DiskoConfig:    "d.nix",
		HardwareConfig: "h.nix",
		LuksDevices:    []string{"cryptroot", "vault"},
		Passwords:      "firstboot",
	}}}
	fake := &fakeExec{hold: true}
	dir := t.TempDir()
	m := newModel(context.Background(), Options{
		Table:       table,
		AnswersFile: filepath.Join(dir, "answers.json"),
		SelfExe:     "/proc/self/exe",
		ListDisks: func(context.Context) ([]lsblk.Disk, string, error) {
			return []lsblk.Disk{
				{Name: "nvme0n1", Size: 500107862016, Model: "Samsung SSD 970", Type: "disk", Tran: "nvme"},
				{Name: "sda", Type: "disk", Tran: "usb"},
				{Name: "sr0", Type: "rom"},
			}, "sr0", nil
		},
		Probe: func(context.Context) engine.NetResult { return engine.NetResult{OK: true, Detail: "HTTP 200"} },
		Exec:  fake.exec,
	})
	// The live ISO writes state to /run, but the package's tests run in a Nix
	// build sandbox where /run is not writable. Point the UI's temporary state
	// at this test's temp directory, just as the engine tests do.
	m.paths.StateDir = filepath.Join(dir, "run", "sunflake")
	m.paths.LogFile = filepath.Join(m.paths.StateDir, "install.log")
	return m, fake
}

// drive feeds messages to the model like Bubble Tea would: it runs the
// command each update returns and feeds the resulting message back. A
// command that does not answer at once is dropped: the cursor's blink and
// the spinner's tick wait on purpose, and nothing in the UI listens to
// them. It stops at quitMsg.
func drive(m model, msgs ...tea.Msg) model {
	queue := append([]tea.Msg(nil), msgs...)
	for steps := 0; len(queue) > 0; steps++ {
		if steps > 10000 {
			panic("drive: the model did not settle")
		}
		msg := queue[0]
		queue = queue[1:]
		next, cmd := m.Update(msg)
		m = next.(model)
		if _, done := msg.(quitMsg); done {
			return m
		}
		if cmd != nil {
			queue = append(queue, runAll(cmd)...)
		}
	}
	return m
}

// runAll runs a command the way Bubble Tea's program does: a batch or a
// sequence is expanded and each part runs on its own, so a part that waits
// forever (the cursor's blink, the spinner's tick) holds up nothing.
func runAll(cmd tea.Cmd) []tea.Msg {
	msg := runForAWhile(cmd)
	switch msg := msg.(type) {
	case nil:
		return nil
	case tea.BatchMsg:
		var msgs []tea.Msg
		for _, c := range msg {
			msgs = append(msgs, runAll(c)...)
		}
		return msgs
	}
	if cmds, ok := sequenceCommands(msg); ok {
		var msgs []tea.Msg
		for _, c := range cmds {
			msgs = append(msgs, runAll(c)...)
		}
		return msgs
	}
	return []tea.Msg{msg}
}

// sequenceCommands unwraps tea.sequenceMsg, which is unexported: a sequence
// is a slice of commands the program runs one after the other.
func sequenceCommands(msg tea.Msg) ([]tea.Cmd, bool) {
	v := reflect.ValueOf(msg)
	if v.Kind() != reflect.Struct || v.Type().Name() != "sequenceMsg" || v.NumField() != 1 || v.Field(0).Kind() != reflect.Slice {
		return nil, false
	}
	field := v.Field(0)
	cmds := make([]tea.Cmd, field.Len())
	for i := range cmds {
		cmds[i], _ = field.Index(i).Interface().(tea.Cmd)
	}
	return cmds, true
}

// runForAWhile runs a command and gives it a moment to answer.
func runForAWhile(cmd tea.Cmd) tea.Msg {
	done := make(chan tea.Msg, 1)
	go func() { done <- cmd() }()
	select {
	case msg := <-done:
		return msg
	case <-time.After(2 * time.Millisecond):
		return nil
	}
}

// ready is a model on the network screen with its answer and its disks in.
func ready(t *testing.T) (model, *fakeExec) {
	t.Helper()
	m, fake := newTestModel(t)
	m = drive(m, tea.WindowSizeMsg{Width: 80, Height: 24}, m.probe()(), m.loadDisks()())
	return m, fake
}

// typed turns a string into the key messages that enter it.
func typed(s string) []tea.Msg {
	var msgs []tea.Msg
	for _, r := range s {
		switch r {
		case '\b':
			msgs = append(msgs, tea.KeyMsg{Type: tea.KeyBackspace})
		default:
			msgs = append(msgs, tea.KeyMsg{Type: tea.KeyRunes, Runes: []rune{r}})
		}
	}
	return msgs
}

func keys(s ...string) []tea.Msg {
	var msgs []tea.Msg
	for _, k := range s {
		msgs = append(msgs, key(k))
	}
	return msgs
}

func erase(n int) []tea.Msg { return typed(strings.Repeat("\b", n)) }

// quitBy presses k, which must end the UI, and returns the final model.
func (m model) quitBy(t *testing.T, k string) model {
	t.Helper()
	next, cmd := m.Update(key(k))
	m = next.(model)
	if cmd == nil {
		t.Fatalf("%s did not end the UI (phase %d)", k, m.phase)
	}
	msg := cmd()
	if _, ok := msg.(quitMsg); !ok {
		t.Fatalf("%s produced %T, want quitMsg", k, msg)
	}
	next, cmd = m.Update(msg)
	m = next.(model)
	if cmd == nil {
		t.Fatal("quitMsg did not make the program quit")
	}
	return m
}

// toReview answers every screen up to the review, starting from the
// network screen.
// answerSecretTypes enters a secret twice, with a wrong repeat in between
// that must be refused, on whichever form is current.
func answerSecretTypes(t *testing.T, m model, secret string, phase phase) model {
	t.Helper()
	m = drive(m, typed(secret)...)
	m = drive(m, key("enter"))
	m = drive(m, typed("mismatch")...)
	m = drive(m, key("enter"))
	if m.phase != phase {
		t.Fatalf("a repeat that differs was accepted on phase %d", phase)
	}
	m = drive(m, erase(len("mismatch"))...)
	m = drive(m, typed(secret)...)
	return drive(m, key("enter"))
}

// answerPassphrases answers every LUKS device on the passphrase screen.
func answerPassphrases(t *testing.T, m model) model {
	t.Helper()
	for _, secret := range []string{luksSecret, luksSecret + "2"} {
		m = answerSecretTypes(t, m, secret, phasePassphrases)
	}
	if m.phase != phasePasswords {
		t.Fatalf("passphrases: phase %d", m.phase)
	}
	return m
}

// answerPasswords answers root and user on the password screen.
func answerPasswords(t *testing.T, m model) model {
	t.Helper()
	for _, secret := range []string{rootSecret, userSecret} {
		m = answerSecretTypes(t, m, secret, phasePasswords)
	}
	if m.phase != phaseReview {
		t.Fatalf("passwords: phase %d", m.phase)
	}
	return m
}

// answerConfirm types the confirmation, first wrongly, on the confirmation
// screen.
func answerConfirm(t *testing.T, m model) model {
	t.Helper()
	m = drive(m, erase(len(m.v.ans.Confirm))...)
	m = drive(m, typed("wipe /dev/nvme0n1")...)
	m = drive(m, key("enter"))
	if m.phase != phaseConfirm {
		t.Fatal("a confirmation that differs was accepted")
	}
	m = drive(m, erase(len("wipe /dev/nvme0n1"))...)
	m = drive(m, typed(wipeConfirm)...)
	m = drive(m, key("enter"))
	if m.phase != phasePassphrases {
		t.Fatalf("confirmation: phase %d", m.phase)
	}
	return m
}

// toReview answers every screen up to the review, from wherever the model
// is: the network screen, the host and disk screen, or the confirmation.
func toReview(t *testing.T, m model) model {
	t.Helper()
	switch m.phase {
	case phaseNetwork:
		m = drive(m, keys("down", "down", "enter")...) // Continue
		fallthrough
	case phaseHostDisk:
		if m.phase != phaseHostDisk {
			t.Fatalf("Continue: phase %d", m.phase)
		}
		m = drive(m, key("enter")) // host
		m = drive(m, key("enter")) // disk
		if m.phase != phaseConfirm {
			t.Fatalf("host and disk: phase %d", m.phase)
		}
		fallthrough
	case phaseConfirm:
		m = answerConfirm(t, m)
		fallthrough
	case phasePassphrases:
		m = answerPassphrases(t, m)
		m = answerPasswords(t, m)
	}
	if m.phase != phaseReview {
		t.Fatalf("toReview ended on phase %d", m.phase)
	}
	return m
}

func TestNetworkScreen(t *testing.T) {
	m, fake := newTestModel(t)
	m = drive(m, tea.WindowSizeMsg{Width: 80, Height: 24})
	view := m.View()
	for _, want := range []string{"Checking that cache.nixos.org", "Open nmtui", "Re-check", "Ctrl-Alt-F2"} {
		if !strings.Contains(view, want) {
			t.Errorf("the network screen is missing %q:\n%s", want, view)
		}
	}
	if strings.Contains(view, "Continue") {
		t.Error("Continue is offered before the probe answered")
	}

	// A failed probe: no Continue, and the way out is on the screen.
	m = drive(m, netMsg{engine.NetResult{Detail: "no route to host"}})
	if view = m.View(); !strings.Contains(view, "no route to host") || !strings.Contains(view, engine.NetworkHelp) {
		t.Errorf("a failed probe does not explain itself:\n%s", view)
	}
	if strings.Contains(view, "\n› Continue") {
		t.Error("Continue is offered when the network is down")
	}
	// Re-check probes again (the fake answers well this time).
	m = drive(m, key("down"), key("enter")) // Re-check
	if m.phase != phaseNetwork || !m.net.OK || len(fake.calls) != 0 {
		t.Fatalf("Re-check: phase %d, network ok %t, calls %v", m.phase, m.net.OK, fake.calls)
	}
	fake.hold = false
	m = drive(m, key("up"), key("enter")) // Open nmtui
	if len(fake.calls) != 1 || strings.Join(fake.calls[0], " ") != "nmtui" {
		t.Fatalf("Open nmtui ran %v", fake.calls)
	}

	// A good probe offers Continue.
	m = drive(m, netMsg{engine.NetResult{OK: true, Detail: "HTTP 200"}})
	if view = m.View(); !strings.Contains(view, "Continue") || strings.Contains(view, "needs a working network") {
		t.Errorf("Continue is not offered when the network works:\n%s", view)
	}

	// q and Ctrl-C leave with exit status 0 from the network screen. The VM
	// smoke test relies on this.
	if out := m.quitBy(t, "q"); out.exitCode != 0 || out.final != "" {
		t.Errorf("q: exit %d, final %q", out.exitCode, out.final)
	}
	if out := m.quitBy(t, "ctrl+c"); out.exitCode != 0 {
		t.Errorf("Ctrl-C: exit %d", out.exitCode)
	}
}

// resized is the model after the terminal told its size, which is what
// lays a huh form out; a test has no terminal to ask.
func resized(m model) model { return drive(m, tea.WindowSizeMsg{Width: 80, Height: 24}) }

func TestCtrlCLeavesEveryScreenBeforeTheRun(t *testing.T) {
	m, _ := ready(t)
	for _, phase := range []phase{phaseNetwork, phaseHostDisk, phaseConfirm, phasePassphrases, phasePasswords} {
		if m.phase != phase {
			t.Fatalf("on phase %d, expected %d", m.phase, phase)
		}
		if out := m.quitBy(t, "ctrl+c"); out.exitCode != 0 {
			t.Errorf("Ctrl-C on phase %d: exit %d", phase, out.exitCode)
		}
		switch phase {
		case phaseNetwork:
			m = drive(m, keys("down", "down", "enter")...)
		case phaseHostDisk:
			m = drive(m, key("enter"), key("enter"))
		case phaseConfirm:
			m = answerConfirm(t, m)
		case phasePassphrases:
			m = answerPassphrases(t, m)
		}
	}
}

func TestHostAndDiskScreenOffersRealDisks(t *testing.T) {
	m, _ := ready(t)
	m = drive(m, keys("down", "down", "enter")...)
	view := resized(m).View()
	for _, want := range []string{"tower", "/dev/nvme0n1", "465.8 GiB", "Samsung SSD 970", "Other (type a path)"} {
		if !strings.Contains(view, want) {
			t.Errorf("the disk screen is missing %q:\n%s", want, view)
		}
	}
	for _, gone := range []string{"/dev/sda", "/dev/sr0"} {
		if strings.Contains(view, gone) {
			t.Errorf("the disk screen offers %s", gone)
		}
	}
}

func TestTypedDiskPath(t *testing.T) {
	m, _ := ready(t)
	m = drive(m, keys("down", "down", "enter")...)
	// Choose "Other (type a path)": past the host, then down from the first
	// (only real) disk option to Other.
	m = drive(m, key("enter"))
	m = drive(m, key("down"))
	m = drive(m, key("enter"))
	if m.phase != phaseHostDisk && m.phase != phaseDiskPath {
		t.Fatalf("phase %d", m.phase)
	}
	if m.phase != phaseDiskPath {
		t.Fatalf("Other did not ask for a path (phase %d)", m.phase)
	}
	m = drive(m, typed("relative/path")...)
	m = drive(m, key("enter"))
	if m.phase != phaseDiskPath {
		t.Fatal("a path outside /dev was accepted")
	}
	m = drive(m, erase(len("relative/path"))...)
	m = drive(m, typed("/dev/disk/by-id/nvme-XYZ")...)
	m = drive(m, key("enter"))
	if m.phase != phaseConfirm || m.v.ans.Disk != "/dev/disk/by-id/nvme-XYZ" {
		t.Fatalf("typed path: phase %d, disk %q", m.phase, m.v.ans.Disk)
	}
	if !strings.Contains(m.View(), wipeConfirmFor("/dev/disk/by-id/nvme-XYZ")) {
		t.Errorf("the confirmation does not name the typed disk:\n%s", m.View())
	}
}

func wipeConfirmFor(disk string) string { return "WIPE " + disk }

func TestReviewRunAndResult(t *testing.T) {
	m, fake := ready(t)
	m = toReview(t, m)

	view := m.View()
	for _, want := range []string{"tower", "/dev/nvme0n1", wipeConfirm, "cryptroot, vault"} {
		if !strings.Contains(view, want) {
			t.Errorf("the review is missing %q:\n%s", want, view)
		}
	}
	for _, secret := range []string{luksSecret, rootSecret, userSecret} {
		if strings.Contains(view, secret) {
			t.Errorf("the review shows the secret %q", secret)
		}
	}

	// Back returns to the host and disk screen with the answers kept.
	m = drive(m, key("b"))
	if m.phase != phaseHostDisk || m.v.diskChoice != "/dev/nvme0n1" || m.v.ans.Host != "tower" || m.v.ans.RootPassword != rootSecret {
		t.Fatalf("back: phase %d, disk %q, host %q", m.phase, m.v.diskChoice, m.v.ans.Host)
	}

	// Enter on the review runs the engine with the answers file.
	m = toReview(t, m)
	m = drive(m, key("enter"))
	if m.phase != phaseRunning || len(fake.calls) != 1 {
		t.Fatalf("Enter on the review: phase %d, calls %v, runErr=%v, view=%s", m.phase, fake.calls, m.runErr, m.View())
	}
	if argv := strings.Join(fake.calls[0], " "); argv != "/proc/self/exe run --answers "+m.opts.AnswersFile {
		t.Errorf("the engine was started as %q", argv)
	}
	data, err := os.ReadFile(m.opts.AnswersFile)
	if err != nil {
		t.Fatalf("the answers file was not written: %v", err)
	}
	info, _ := os.Stat(m.opts.AnswersFile)
	if info.Mode().Perm() != 0o600 {
		t.Errorf("answers file mode = %o, want 600", info.Mode().Perm())
	}
	for _, want := range []string{`"host":"tower"`, `"disk":"/dev/nvme0n1"`, `"confirm":"` + wipeConfirm + `"`,
		`"cryptroot":"` + luksSecret + `"`, `"vault":"` + luksSecret + `2"`,
		`"rootPassword":"` + rootSecret + `"`, `"userPassword":"` + userSecret + `"`} {
		if !strings.Contains(string(data), want) {
			t.Errorf("the answers file is missing %s: %s", want, data)
		}
	}
	// Ctrl-C while the engine runs is the engine's, not the UI's.
	next, _ := m.Update(key("ctrl+c"))
	if after := next.(model); after.exitCode != 0 || after.phase != phaseRunning {
		t.Error("Ctrl-C during the run ended the UI")
	}

	// A successful engine: exit 0, the receipt, and the answers file gone.
	m = drive(m, execMsg{kind: "run"})
	if m.phase != phaseResult || m.exitCode != 0 {
		t.Fatalf("after a successful run: phase %d, exit %d", m.phase, m.exitCode)
	}
	if _, err := os.Stat(m.opts.AnswersFile); !os.IsNotExist(err) {
		t.Error("the answers file survived the run")
	}
	view = m.View()
	for _, want := range []string{"The install finished", "Reboot", "Return to shell", "2 LUKS passphrases", "rebuild home"} {
		if !strings.Contains(view, want) {
			t.Errorf("the result screen is missing %q:\n%s", want, view)
		}
	}

	// "Return to shell" leaves the receipt on the screen and exits 0.
	out := drive(m, key("down")).quitBy(t, "enter")
	if out.exitCode != 0 || !strings.Contains(out.final, "rebuild home") {
		t.Errorf("return to shell: exit %d, final %q", out.exitCode, out.final)
	}

	// "Reboot" runs reboot on the terminal.
	fake.calls = nil
	m = drive(m, key("enter")) // Reboot is the first choice
	if m.phase != phaseRunning || len(fake.calls) != 1 || strings.Join(fake.calls[0], " ") != "reboot" {
		t.Fatalf("Reboot: phase %d, calls %v", m.phase, fake.calls)
	}
	// reboot only returns when it failed; then the screen says so.
	m = drive(m, execMsg{kind: "reboot", err: errors.New("reboot: failed")})
	if m.phase != phaseResult || !strings.Contains(m.View(), "did not reboot") || strings.Contains(m.View(), "did not finish") {
		t.Fatalf("a failed reboot is reported as a failed install:\n%s", m.View())
	}
}

func TestFailedRun(t *testing.T) {
	m, fake := ready(t)
	// A real exit status, from a process that really failed.
	fake.err = exec.Command("sh", "-c", "exit 2").Run()
	var exitErr *exec.ExitError
	if !errors.As(fake.err, &exitErr) {
		t.Fatalf("the fixture did not produce an exit status: %v", fake.err)
	}
	m = drive(drive(toReview(t, m), key("enter")), execMsg{kind: "run", err: fake.err})
	if m.phase != phaseResult || m.exitCode != 2 {
		t.Fatalf("after a refused run: phase %d, exit %d", m.phase, m.exitCode)
	}
	view := m.View()
	for _, want := range []string{"did not finish", "exit status 2", engine.DefaultPaths().LogFile, "Return to shell"} {
		if !strings.Contains(view, want) {
			t.Errorf("the failure screen is missing %q:\n%s", want, view)
		}
	}
	if strings.Contains(view, "Reboot") {
		t.Error("a failed install offers Reboot")
	}
	if _, err := os.Stat(m.opts.AnswersFile); !os.IsNotExist(err) {
		t.Error("the answers file survived a failed run")
	}
	out := m.quitBy(t, "q")
	if out.exitCode != 2 || !strings.Contains(out.final, "did not finish") {
		t.Errorf("leaving after failure: exit %d, final %q", out.exitCode, out.final)
	}
}

func TestNetworkScreenWithoutDisksStillOffersOther(t *testing.T) {
	m, _ := newTestModel(t)
	m.opts.ListDisks = func(context.Context) ([]lsblk.Disk, string, error) {
		return nil, "", context.DeadlineExceeded
	}
	m = drive(drive(m, m.probe()()), keys("down", "down", "enter")...)
	m = drive(m, m.loadDisks()())
	view := resized(m).View()
	if m.phase != phaseHostDisk || !strings.Contains(view, "could not list disks") || !strings.Contains(view, "Other (type a path)") {
		t.Fatalf("a failed listing broke the disk screen:\n%s", view)
	}
}
