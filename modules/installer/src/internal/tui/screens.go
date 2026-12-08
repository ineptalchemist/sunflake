package tui

import (
	"errors"
	"fmt"
	"os"
	"os/exec"
	"strings"

	"github.com/charmbracelet/bubbletea"
	"github.com/charmbracelet/huh"
	"github.com/charmbracelet/lipgloss"

	"sunflake/installer/internal/answers"
	"sunflake/installer/internal/engine"
	"sunflake/installer/internal/hosts"
	"sunflake/installer/internal/lsblk"
)

var (
	titleStyle   = lipgloss.NewStyle().Bold(true)
	dimStyle     = lipgloss.NewStyle().Faint(true)
	goodStyle    = lipgloss.NewStyle().Foreground(lipgloss.Color("2"))
	badStyle     = lipgloss.NewStyle().Foreground(lipgloss.Color("1"))
	warningStyle = lipgloss.NewStyle().Foreground(lipgloss.Color("3"))
	pickStyle    = lipgloss.NewStyle().Bold(true)
	labelStyle   = lipgloss.NewStyle().Bold(true)
)

// OtherDisk is the disk picker's "Other (type a path)" choice. It is a
// sentinel rather than "": huh selects the option whose value is the zero
// value before a field is bound, so "" would pre-select "Other".
const OtherDisk = "\x00other"

// The result screen's actions.
const (
	resultReboot = iota
	resultShell
)

// header is the line every screen starts with, with the screen's number.
func (m model) header() string {
	step := map[phase]string{
		phaseNetwork:     "network",
		phaseHostDisk:    "host and disk",
		phaseDiskPath:    "disk",
		phaseConfirm:     "confirmation",
		phasePassphrases: "passphrases",
		phasePasswords:   "passwords",
		phaseReview:      "review",
		phaseRunning:     "installing",
		phaseResult:      "done",
	}[m.phase]
	return titleStyle.Render("Sunflake installer") + dimStyle.Render("  ·  "+step) + "\n\n"
}

func (m model) View() string {
	switch m.phase {
	case phaseNetwork:
		return m.viewNetwork()
	case phaseReview:
		return m.viewReview()
	case phaseResult:
		return m.viewResult()
	case phaseRunning:
		return m.header() + "Installing. The engine's output follows on this screen.\n"
	default:
		return m.header() + m.viewForm()
	}
}

// viewNetwork is the first screen: the probe's result, how to fix it, and
// the actions.
func (m model) viewNetwork() string {
	var b strings.Builder
	b.WriteString(m.header())
	switch {
	case m.checking:
		b.WriteString(dimStyle.Render("○ Checking that cache.nixos.org answers…") + "\n")
	case m.net.OK:
		b.WriteString(goodStyle.Render("● "+m.net.String()) + "\n")
	default:
		b.WriteString(badStyle.Render("✗ "+m.net.String()) + "\n")
	}
	b.WriteString("\n")
	b.WriteString("The install downloads the system from cache.nixos.org, so the\n")
	b.WriteString("network has to work first. " + engine.NetworkHelp + "\n\n")
	for i, label := range m.networkActions() {
		marker, style := "  ", lipgloss.NewStyle()
		if i == m.netPick {
			marker, style = "› ", pickStyle
		}
		b.WriteString(style.Render(marker+label) + "\n")
	}
	b.WriteString("\n" + dimStyle.Render("↑/↓ choose · Enter runs · q or Ctrl-C leaves (a root shell stays here)") + "\n")
	return b.String()
}

// networkActions lists the actions; Continue is only offered once the
// network works.
func (m model) networkActions() []string {
	actions := []string{"Open nmtui", "Re-check"}
	if m.net.OK {
		actions = append(actions, "Continue")
	}
	return actions
}

func (m model) viewForm() string {
	if m.form == nil {
		return dimStyle.Render("Looking for disks…") + "\n"
	}
	var b strings.Builder
	b.WriteString(m.form.View())
	b.WriteString("\n\n" + dimStyle.Render("Enter moves on · Shift-Tab goes back · Ctrl-C leaves") + "\n")
	return b.String()
}

// viewReview shows every answer except the secrets.
func (m model) viewReview() string {
	host, _ := m.opts.Table.Host(m.v.ans.Host)
	rows := [][2]string{
		{"Host", m.v.ans.Host},
		{"Disk", m.v.ans.Disk + m.diskNote()},
		{"You typed", m.v.ans.Confirm},
		{"LUKS devices", strings.Join(host.LuksDevices, ", ") + " (a passphrase is set for each)"},
		{"Passwords", "root and user are set"},
	}
	var b strings.Builder
	b.WriteString(m.header())
	for _, row := range rows {
		b.WriteString(labelStyle.Render(row[0]) + strings.Repeat(" ", 14-len(row[0])) + row[1] + "\n")
	}
	b.WriteString("\n" + warningStyle.Render("Everything on "+m.v.ans.Disk+" is erased. This cannot be undone.") + "\n\n")
	b.WriteString(dimStyle.Render("Enter starts the install · b goes back to the host and disk · q or Ctrl-C leaves") + "\n")
	return b.String()
}

// diskNote describes the chosen disk when it is one lsblk listed.
func (m model) diskNote() string {
	for _, d := range m.disks {
		if "/dev/"+d.Name == m.v.ans.Disk {
			return fmt.Sprintf("  (%s, %s)", lsblk.GiB(d.Size), strings.TrimSpace(d.Model+" "+d.Serial))
		}
	}
	return ""
}

func (m model) viewResult() string {
	var b strings.Builder
	b.WriteString(m.header())
	if m.runErr != nil {
		b.WriteString(badStyle.Render("The install did not finish.") + "\n\n")
		b.WriteString(fmt.Sprintf("%v\n\n", m.runErr))
		b.WriteString("The full log is " + m.paths.LogFile + ".\n\n")
	} else {
		b.WriteString(goodStyle.Render("The install finished.") + "\n\n")
		b.WriteString(engine.Receipt(m.v.ans.Host, m.host()) + "\n")
	}
	if m.note != "" {
		b.WriteString("\n" + warningStyle.Render(m.note) + "\n\n")
	}
	for i, label := range m.resultActions() {
		marker, style := "  ", lipgloss.NewStyle()
		if i == m.pick {
			marker, style = "› ", pickStyle
		}
		b.WriteString(style.Render(marker+label) + "\n")
	}
	b.WriteString("\n" + dimStyle.Render("↑/↓ choose · Enter runs · q or Ctrl-C returns to the shell") + "\n")
	return b.String()
}

func (m model) resultActions() []string {
	if m.runErr != nil {
		return []string{"Return to shell"}
	}
	return []string{"Reboot", "Return to shell"}
}

func (m model) host() *hosts.Host {
	host, _ := m.opts.Table.Host(m.v.ans.Host)
	return host
}

// startForm switches to a phase and installs its form. The caller runs
// form.Init() and hands the returned commands to Bubble Tea.
func (m *model) startForm(phase phase, fields ...huh.Field) {
	m.phase, m.form = phase, huh.NewForm(huh.NewGroup(fields...).WithShowHelp(true))
}

// startHostDisk builds the host and disk screen. It waits for the disk
// listing when that has not arrived yet.
func (m *model) startHostDisk() {
	m.phase, m.form = phaseHostDisk, nil
	if m.disks == nil && m.diskErr == "" {
		return // disksMsg calls again
	}
	hostOptions := []huh.Option[string]{}
	for _, name := range m.opts.Table.Names() {
		host, _ := m.opts.Table.Host(name)
		if host.Installable() != nil {
			continue
		}
		hostOptions = append(hostOptions, huh.NewOption(
			fmt.Sprintf("%s  (%d LUKS devices)", name, len(host.LuksDevices)), name))
	}
	diskOptions := []huh.Option[string]{}
	for _, d := range engine.InstallableDisks(m.disks, m.installerDisk) {
		diskOptions = append(diskOptions, huh.NewOption(d.Label(), "/dev/"+d.Name))
	}
	diskOptions = append(diskOptions, huh.NewOption("Other (type a path)", OtherDisk))
	diskTitle := "Disk (everything on it is erased)"
	if m.diskErr != "" {
		diskTitle += " — could not list disks: " + m.diskErr
	}
	m.startForm(phaseHostDisk,
		huh.NewSelect[string]().Title("Host").Options(hostOptions...).Value(&m.v.ans.Host),
		huh.NewSelect[string]().Title(diskTitle).Options(diskOptions...).Value(&m.v.diskChoice),
	)
}

func (m *model) startDiskPath() {
	m.v.diskPath = m.v.ans.Disk
	m.startForm(phaseDiskPath,
		huh.NewInput().Title("Path of the disk to install to").
			Placeholder("/dev/sdX or /dev/nvme0n1").
			Validate(func(s string) error {
				if !isDevicePath(s) {
					return errors.New("not a whole-disk path such as /dev/sdb")
				}
				return nil
			}).
			Value(&m.v.diskPath),
	)
}

func (m *model) startConfirm() {
	m.v.ans.Confirm = ""
	want := answers.ExpectedConfirm(m.v.ans.Disk)
	m.startForm(phaseConfirm,
		huh.NewInput().Title("Type "+want+" to confirm").
			Validate(func(s string) error {
				if s != want {
					return fmt.Errorf("it must be exactly %q", want)
				}
				return nil
			}).
			Value(&m.v.ans.Confirm),
	)
}

func (m *model) startPassphrases() {
	devices := m.host().LuksDevices
	m.v.passes, m.v.passConfirm = make([]string, len(devices)), make([]string, len(devices))
	fields := []huh.Field{}
	for i, name := range devices {
		fields = append(fields,
			huh.NewInput().Title("Passphrase for the LUKS device "+name).
				EchoMode(huh.EchoModePassword).
				Validate(notEmpty("the passphrase")).
				Value(&m.v.passes[i]),
			huh.NewInput().Title("Repeat the passphrase for "+name).
				EchoMode(huh.EchoModePassword).
				Validate(func(s string) error {
					if s == "" {
						return errors.New("repeat the passphrase")
					}
					if s != m.v.passes[i] {
						return errors.New("the two passphrases differ")
					}
					return nil
				}).
				Value(&m.v.passConfirm[i]),
		)
	}
	m.startForm(phasePassphrases, fields...)
}

func (m *model) startPasswords() {
	// Secrets are never prefilled from an earlier pass through the screen.
	m.v.ans.RootPassword, m.v.ans.UserPassword, m.v.rootConfirm, m.v.userConfirm = "", "", "", ""
	fields := []huh.Field{
		huh.NewInput().Title("Password for root").Description("Also asked at the first boot, before `user` exists.").
			EchoMode(huh.EchoModePassword).Validate(notEmpty("the password")).Value(&m.v.ans.RootPassword),
		huh.NewInput().Title("Repeat the password for root").
			EchoMode(huh.EchoModePassword).
			Validate(sameAs(&m.v.ans.RootPassword, "the two passwords differ")).Value(&m.v.rootConfirm),
		huh.NewInput().Title("Password for user").Description("The account you log in with.").
			EchoMode(huh.EchoModePassword).Validate(notEmpty("the password")).Value(&m.v.ans.UserPassword),
		huh.NewInput().Title("Repeat the password for user").
			EchoMode(huh.EchoModePassword).
			Validate(sameAs(&m.v.ans.UserPassword, "the two passwords differ")).Value(&m.v.userConfirm),
	}
	m.startForm(phasePasswords, fields...)
}

func notEmpty(what string) func(string) error {
	return func(s string) error {
		if s == "" {
			return errors.New("enter " + what)
		}
		return nil
	}
}

func sameAs(other *string, msg string) func(string) error {
	return func(s string) error {
		if s == "" {
			return errors.New("repeat the password")
		}
		if s != *other {
			return errors.New(msg)
		}
		return nil
	}
}

// isDevicePath is the shape of a disk path the engine accepts.
func isDevicePath(s string) bool {
	return len(s) > 5 && strings.HasPrefix(s, "/dev/") && !strings.ContainsAny(s, " \"\n\t$")
}

// updateForm feeds a huh form and moves on when it is completed.
func (m model) updateForm(msg tea.Msg) (tea.Model, tea.Cmd) {
	if m.form == nil {
		return m, nil
	}
	next, cmd := m.form.Update(msg)
	m.form, _ = next.(*huh.Form)
	if m.form.State != huh.StateCompleted {
		return m, cmd
	}
	return m.formDone()
}

// formDone is the transition after a screen's form completed.
func (m model) formDone() (tea.Model, tea.Cmd) {
	switch m.phase {
	case phaseHostDisk:
		if m.v.diskChoice == OtherDisk {
			m.startDiskPath()
		} else {
			m.v.ans.Disk = m.v.diskChoice
			m.startConfirm()
		}
	case phaseDiskPath:
		m.v.ans.Disk = m.v.diskPath
		m.startConfirm()
	case phaseConfirm:
		m.startPassphrases()
	case phasePassphrases:
		if m.v.ans.LuksPassphrases == nil {
			m.v.ans.LuksPassphrases = map[string]string{}
		}
		for i, name := range m.host().LuksDevices {
			m.v.ans.LuksPassphrases[name] = m.v.passes[i]
		}
		m.startPasswords()
	case phasePasswords:
		m.phase, m.form = phaseReview, nil
		return m, nil
	}
	return m, m.form.Init()
}

func (m model) updateReview(msg tea.Msg) (tea.Model, tea.Cmd) {
	keyMsg, ok := msg.(tea.KeyMsg)
	if !ok {
		return m, nil
	}
	switch keyMsg.String() {
	case "enter":
		return m.startRun()
	case "b":
		m.startHostDisk()
		if m.form != nil {
			return m, m.form.Init()
		}
	}
	return m, nil
}

// startRun writes the answers for the engine and runs the engine on the
// terminal. The answers file is removed when the run is over, however it
// ended (see execDone).
func (m model) startRun() (tea.Model, tea.Cmd) {
	if err := os.MkdirAll(m.paths.StateDir, 0o700); err != nil {
		m.runErr = fmt.Errorf("creating %s: %w", m.paths.StateDir, err)
		m.phase = phaseResult
		return m, nil
	}
	_ = os.Chmod(m.paths.StateDir, 0o700)
	if err := answers.Write(m.opts.AnswersFile, m.v.ans); err != nil {
		m.runErr = fmt.Errorf("writing the answers: %w", err)
		m.phase = phaseResult
		return m, nil
	}
	m.phase, m.form, m.pick = phaseRunning, nil, 0
	return m, m.opts.Exec(exec.Command(m.opts.SelfExe, "run", "--answers", m.opts.AnswersFile), func(err error) tea.Msg {
		return execMsg{kind: "run", err: err}
	})
}

func (m model) updateResult(msg tea.Msg) (tea.Model, tea.Cmd) {
	keyMsg, ok := msg.(tea.KeyMsg)
	if !ok {
		return m, nil
	}
	actions := m.resultActions()
	switch keyMsg.String() {
	case "up", "k":
		m.pick = (m.pick - 1 + len(actions)) % len(actions)
	case "down", "j":
		m.pick = (m.pick + 1) % len(actions)
	case "enter":
		if actions[m.pick] == "Reboot" {
			m.phase, m.form = phaseRunning, nil
			return m, m.opts.Exec(exec.Command("reboot"), func(err error) tea.Msg {
				return execMsg{kind: "reboot", err: err}
			})
		}
		return m, m.quit(m.exitCode, m.resultText())
	}
	return m, nil
}

// execDone handles the end of a command that ran on the terminal.
func (m model) execDone(msg execMsg) (tea.Model, tea.Cmd) {
	switch msg.kind {
	case "run":
		// Whatever happened, the answers file goes now: it holds secrets.
		os.Remove(m.opts.AnswersFile)
		m.runErr, m.exitCode, m.note = msg.err, processExitCode(msg.err), ""
		m.phase, m.pick = phaseResult, 0
	case "reboot":
		// `reboot` only returns when it failed; say so and stay.
		m.note = fmt.Sprintf("The machine did not reboot (%v). Return to the shell and run `reboot` yourself.", msg.err)
		m.phase, m.pick = phaseResult, len(m.resultActions())-1
	}
	return m, nil
}

// processExitCode is a child's exit status; 1 when it could not run.
func processExitCode(err error) int {
	var exitErr *exec.ExitError
	if errors.As(err, &exitErr) && exitErr.ExitCode() > 0 {
		return exitErr.ExitCode()
	}
	if err == nil {
		return 0
	}
	return 1
}

// resultText is what stays on the screen after the UI is gone.
func (m model) resultText() string {
	if m.runErr != nil {
		return "\nThe install did not finish: " + m.runErr.Error() + "\nThe full log is " + m.paths.LogFile + ".\n"
	}
	return "\n" + engine.Receipt(m.v.ans.Host, m.host())
}

// values is what the huh fields are bound to. The model keeps a pointer to
// it (see model.v).
type values struct {
	ans         answers.Answers
	diskChoice  string // OtherDisk means "Other (type a path)"
	diskPath    string // the typed path when OtherDisk was chosen
	passes      []string
	passConfirm []string
	rootConfirm string
	userConfirm string
}
