// Package tui is the terminal UI: the screens that collect the answers, then
// the engine, run on the same terminal so its output is seen live.
//
// Screens, in order: network, host and disk, the disk path when "Other" was
// chosen, the wipe confirmation, LUKS passphrases, account passwords, a
// review, the run, and the result. Ctrl-C leaves from any screen before the
// run with exit status 0, leaving the root shell the installer started from.
package tui

import (
	"context"

	"fmt"
	"io"

	"os/exec"

	"github.com/charmbracelet/bubbletea"
	"github.com/charmbracelet/huh"

	"sunflake/installer/internal/engine"
	"sunflake/installer/internal/hosts"
	"sunflake/installer/internal/lsblk"
)

// Options configure the UI. The function fields are the parts that touch the
// machine; a test replaces them.
type Options struct {
	Table  *hosts.Table
	Stdout io.Writer
	Stderr io.Writer

	// ListDisks lists whole disks and the installer's own disk.
	ListDisks func(ctx context.Context) ([]lsblk.Disk, string, error)
	// Probe checks the network.
	Probe func(ctx context.Context) engine.NetResult
	// Exec runs a command on the terminal and reports how it ended.
	Exec func(cmd *exec.Cmd, done tea.ExecCallback) tea.Cmd
	// AnswersFile is where the answers are written for the engine.
	AnswersFile string
	// SelfExe is this program, run again for the engine.
	SelfExe string
}

// Run starts the UI and returns the process's exit status: the engine's
// after an install, 0 when the user left before running it.
func Run(ctx context.Context, opts Options) int {
	m := newModel(ctx, opts)
	p := tea.NewProgram(m, tea.WithAltScreen(), tea.WithOutput(opts.Stdout))
	out, err := p.Run()
	if err != nil {
		fmt.Fprintln(opts.Stderr, "sunflake-install:", err)
		return 1
	}
	final := out.(model)
	// The result stays on the screen after the UI is gone.
	if final.final != "" {
		fmt.Fprintln(opts.Stdout, final.final)
	}
	return final.exitCode
}

type phase int

const (
	phaseNetwork phase = iota
	phaseHostDisk
	phaseDiskPath
	phaseConfirm
	phasePassphrases
	phasePasswords
	phaseReview
	phaseRunning
	phaseResult
)

// The network screen's actions, in order.
const (
	actionNmtui = iota
	actionRecheck
	actionContinue
)

type model struct {
	ctx      context.Context
	opts     Options
	paths    engine.Paths
	phase    phase
	width    int
	height   int
	net      engine.NetResult
	checking bool
	netPick  int

	disks   []lsblk.Disk
	diskErr string

	// v holds everything a huh field is bound to by pointer. It is heap
	// allocated: Update has a value receiver, so a pointer into the model
	// itself would be left writing to a stale copy of it.
	v             *values
	installerDisk string // base name of the disk the installer runs from
	note          string // shown on the result screen
	form          *huh.Form

	runErr   error
	exitCode int // the engine's exit status after a run
	pick     int // the result screen's choice
	final    string
}

type (
	netMsg   struct{ result engine.NetResult }
	disksMsg struct {
		disks     []lsblk.Disk
		installer string
		err       error
	}
	execMsg struct {
		kind string
		err  error
	}
	quitMsg struct{}
)

func newModel(ctx context.Context, opts Options) model {
	paths := engine.DefaultPaths()
	if opts.AnswersFile == "" {
		opts.AnswersFile = paths.AnswersFile
	}
	if opts.SelfExe == "" {
		opts.SelfExe = "/proc/self/exe"
	}
	if opts.ListDisks == nil {
		runner := engine.QuietRunner()
		opts.ListDisks = func(ctx context.Context) ([]lsblk.Disk, string, error) {
			return engine.ListDisks(ctx, runner, paths.InstallerLabel)
		}
	}
	if opts.Probe == nil {
		opts.Probe = func(ctx context.Context) engine.NetResult {
			return engine.ProbeNetwork(ctx, engine.CacheURL)
		}
	}
	if opts.Exec == nil {
		opts.Exec = tea.ExecProcess
	}
	return model{ctx: ctx, opts: opts, paths: paths, checking: true, v: &values{}}
}

func (m model) Init() tea.Cmd {
	return tea.Batch(m.probe(), m.loadDisks(), tea.WindowSize())
}

func (m model) probe() tea.Cmd {
	return func() tea.Msg { return netMsg{m.opts.Probe(m.ctx)} }
}

func (m model) loadDisks() tea.Cmd {
	return func() tea.Msg {
		disks, installer, err := m.opts.ListDisks(m.ctx)
		return disksMsg{disks: disks, installer: installer, err: err}
	}
}

// exec runs a command on the terminal through the UI's exec hook.
func (m model) exec(kind string, argv ...string) tea.Cmd {
	return m.opts.Exec(exec.Command(argv[0], argv[1:]...), func(err error) tea.Msg {
		return execMsg{kind: kind, err: err}
	})
}

// leaving is what stays on the screen after the UI is gone: the result
// when there is one, nothing otherwise.
func (m model) leaving() string {
	if m.phase == phaseResult {
		return m.resultText()
	}
	return ""
}

// quit leaves the UI with an exit status; final is printed after it is gone.
func (m *model) quit(code int, final string) tea.Cmd {
	m.exitCode = code
	m.final = final
	return func() tea.Msg { return quitMsg{} }
}

func key(s string) tea.KeyMsg {
	switch s {
	case "enter":
		return tea.KeyMsg{Type: tea.KeyEnter}
	case "up":
		return tea.KeyMsg{Type: tea.KeyUp}
	case "down":
		return tea.KeyMsg{Type: tea.KeyDown}
	case "ctrl+c":
		return tea.KeyMsg{Type: tea.KeyCtrlC}
	case "end":
		return tea.KeyMsg{Type: tea.KeyEnd}
	case "esc":
		return tea.KeyMsg{Type: tea.KeyEsc}
	}
	return tea.KeyMsg{Type: tea.KeyRunes, Runes: []rune(s)}
}

func (m model) Update(msg tea.Msg) (tea.Model, tea.Cmd) {
	switch msg := msg.(type) {
	case quitMsg:
		return m, tea.Quit

	case tea.WindowSizeMsg:
		m.width, m.height = msg.Width, msg.Height
		return m.forward(msg)

	case netMsg:
		m.net, m.checking = msg.result, false
		return m, nil

	case disksMsg:
		m.disks, m.diskErr, m.installerDisk = msg.disks, "", msg.installer
		if msg.err != nil {
			m.diskErr = msg.err.Error()
		}
		if m.phase == phaseHostDisk && m.form == nil {
			m.startHostDisk()
		}
		return m, nil

	case execMsg:
		return m.execDone(msg)

	case tea.KeyMsg:
		switch msg.String() {
		case "ctrl+c":
			// While the engine runs it owns the terminal, so this cannot
			// arrive then; from every other screen Ctrl-C leaves.
			if m.phase == phaseRunning {
				return m, nil
			}
			return m, m.quit(m.exitCode, m.leaving())
		case "q", "esc":
			// On screens that take no typed text, q leaves too. The VM
			// smoke test relies on this on the network screen.
			if m.phase == phaseNetwork || m.phase == phaseReview || m.phase == phaseResult {
				return m, m.quit(m.exitCode, m.leaving())
			}
		}
	}

	switch m.phase {
	case phaseNetwork:
		return m.updateNetwork(msg)
	case phaseReview:
		return m.updateReview(msg)
	case phaseResult:
		return m.updateResult(msg)
	case phaseHostDisk, phaseDiskPath, phaseConfirm, phasePassphrases, phasePasswords:
		return m.updateForm(msg)
	}
	return m, nil
}

// forward passes a message to the current huh form, if there is one.
func (m model) forward(msg tea.Msg) (tea.Model, tea.Cmd) {
	if m.form != nil {
		next, cmd := m.form.Update(msg)
		m.form, _ = next.(*huh.Form)
		return m, cmd
	}
	return m, nil
}

func (m model) updateNetwork(msg tea.Msg) (tea.Model, tea.Cmd) {
	keyMsg, ok := msg.(tea.KeyMsg)
	if !ok {
		return m, nil
	}
	actions := []int{actionNmtui, actionRecheck}
	if m.net.OK {
		actions = append(actions, actionContinue)
	}
	switch keyMsg.String() {
	case "up", "k":
		m.netPick = (m.netPick - 1 + len(actions)) % len(actions)
	case "down", "j":
		m.netPick = (m.netPick + 1) % len(actions)
	case "enter":
		switch actions[m.netPick] {
		case actionNmtui:
			return m, m.exec("nmtui", "nmtui")
		case actionRecheck:
			m.checking = true
			return m, m.probe()
		case actionContinue:
			m.startHostDisk()
			if m.form != nil {
				return m, m.form.Init()
			}
		}
	}
	return m, nil
}
