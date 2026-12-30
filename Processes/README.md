# Processes.app

A GNUstep task manager modelled on the Windows NT 4 Task Manager:
Applications, Processes and Performance tabs, green-on-black LED meters and
scrolling history graphs, plus memory figures taken the same way
`free -m` and `swapon --show` take them.

    make            # build
    make icon       # redraw Processes.tiff (the icon is drawn in code)
    openapp ./Processes.app

Needs gnustep-gui, libX11 and (at run time only, optional) libXRes.so.1.

## Tabs

**Applications**: top-level X11 windows (`_NET_CLIENT_LIST`, or the
root window's children if no window manager is running), with status and
PID. You can Switch To, Minimize, Maximize, End Task (a polite close
request), Go To Process, and New Task (Run…). The PID comes from
`_NET_WM_PID`. If a program doesn't set it (GNUstep doesn't), the X-Resource
extension supplies it. libXRes is `dlopen`ed, so no -dev package is
needed.

**Processes**: one row per process. Sort by clicking a column header
(▲/▼), and type the start of an image name to jump to it. You can pick
columns with *View ▸ Select Columns…*: Image Name, PID, User, CPU, CPU Time,
Mem Usage (RSS), Peak Mem (VmHWM), Swap Usage (VmSwap), Virtual Size,
Threads, Base Pri, Nice, Page Faults, PF Delta, Status, Last CPU,
Parent PID, Command Line.

* **CPU is for all CPUs combined**, as on NT: 100 % = every core busy.
  On a 24-CPU machine a process that keeps one core busy shows 4.2 %. The
  pseudo-row "System Idle Process" (PID 0) holds the idle share, so the
  column adds up to about 100. Short-lived processes and IRQ time are not
  charged to any process, the same as in `top`.
* End Process (Delete key, button, menu or right-click) asks for confirmation
  and offers Terminate (SIGTERM) or Kill (SIGKILL). End Process Tree
  signals the children first.
* Set Priority maps NT classes to nice: High −10, AboveNormal −5, Normal 0,
  BelowNormal 5, Low 19. Realtime is SCHED_RR. Set Affinity shows one
  checkbox per CPU (`sched_setaffinity`). Raising priority, and acting on
  other users' processes, needs root. You get an error panel otherwise.
* Safety: the selection follows the *process*, not the row. Just before
  sending a signal or changing a process, its start time is checked again,
  so a process that has exited, or a PID that has been reused, is never
  hit.

**Performance**:

| Box | Source |
|-----|--------|
| CPU Usage / History | `/proc/stat` aggregate line (all CPUs combined). *View ▸ CPU History ▸ One Graph Per CPU* switches to a grid with one pane per CPU. *Show Kernel Times* adds a red system+irq+softirq line |
| MEM Usage / History | RAM used = MemTotal − MemAvailable (the `used` column of procps `free`). The history graph also draws the commit charge as a fraction of the commit limit (blue) |
| Swap Usage / History | SwapTotal − SwapFree |
| Totals | open file handles (`/proc/sys/fs/file-nr`), threads, processes, up time |
| Physical Memory (MB) | Total, Available, Free, File Cache (= buff/cache: Buffers + Cached + SReclaimable) |
| Commit Charge (MB) | Committed_AS, CommitLimit, peak seen this session, swap in use |
| Kernel Memory (MB) | Paged = SReclaimable, Nonpaged = SUnreclaim + KernelStack + PageTables, Shared = Shmem |
| free -m | the same table `free -m` prints |
| swapon --show | `/proc/swaps`, in swapon's layout and size units |

The status bar shows the process count, CPU %, and Mem Usage as
(RAM used + swap used) / (RAM + swap), like NT's commit display.

View ▸ Update Speed: High 0.5 s, Normal 1 s, Low 4 s, Paused (*Refresh Now*
is ⌘R). Options: Always On Top, Show Processes From All Users. All settings
and the window frame persist in the `Processes` defaults domain.

Checking: `./Processes.app/Processes -PRDump YES` prints what the app
samples (CPU, free -m table, swapon table, busy processes) without opening a
window, so you can compare it with `free -m`, `swapon` and `top`.

## Source layout

| File | Purpose |
|------|---------|
| `PRSystem` | /proc sampling: CPU deltas, meminfo, swaps, per-process stat/status/cmdline |
| `PRViews` | LED meter, multi-pane history graph, flipped view, the app icon |
| `PRController` | Window, the three tabs, menus, process actions, dialogs |
| `PRX11.c` | Plain C Xlib code for the Applications tab (EWMH plus a fallback for no window manager) |

## GNUstep notes

* GNUstep autoresizes subviews of a *flipped* view using visual margins,
  so "pin to bottom" is `NSViewMaxYMargin` there (`PR_PIN_BOTTOM`).
* `NSTableView setIndicatorImage:inTableColumn:` is not implemented, so the
  sort arrow is put in the header title.
* When a row disappears on `reloadData`, NSTableView keeps the same row
  *index* selected, which is a different process after a refresh. The
  controller re-selects by PID, or deselects.
* Calling `setApplicationIconImage:` at launch blanked the bundle icon in
  the app-icon tile, so it is only used when the TIFF is missing.
* Xlib headers clash with AppKit names, so the X code lives in a `.c` file.
