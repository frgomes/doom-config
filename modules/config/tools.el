;;; modules/config/tools.el -*- lexical-binding: t; -*-
;; Tool settings: ripgrep, Scala/Metals, Org agenda, Projectile, and
;; the external-service path-expansion guard.

;; --- Ripgrep (rg) Configuration ---
;; Optimized for mass find/replace and code navigation
(after! rg
  (setq rg-command-line-flags '("--hidden" "--glob" "!.git/*"))
  (setq rg-group-result t
        rg-show-columns t
        rg-ignore-case 'smart)
  ;; Automatically save all buffers after a mass wgrep change
  (setq wgrep-auto-save-buffer t))

;; --- Language Specifics ---
;; Scala/Metals: the JDK comes from PATH (here mise-managed, with
;; JAVA_HOME set alongside it).  When java is missing, fail with a clear
;; error instead of letting Metals die cryptically.
(after! scala-mode
  (unless (executable-find "java")
    (error "Scala/Metals: no `java' on PATH -- run `mise use java@lts' or set JAVA_HOME")))

;; --- Org (Obsidian) ---
(setq org-directory "~/Documents/org/")

;; GTD agenda: the four gtd files.  (This list used to be the inbox-only
;; fallback for modules/kanban, removed in the 2026-12 review pass;
;; doom+'s org-module agenda guard `(unless org-agenda-files ...)'
;; therefore leaves this list in place.)
(setq org-agenda-files
      (list (expand-file-name "gtd/inbox.org"    org-directory)
            (expand-file-name "gtd/tasks.org"    org-directory)
            (expand-file-name "gtd/projects.org" org-directory)
            (expand-file-name "gtd/meetings.org" org-directory)))

;; Route doom's org-module "t" (Personal todo) capture template at the
;; existing GTD inbox instead of a fresh todo.org.  doom expands relative
;; values against `org-directory'.
(setq +org-capture-todo-file "gtd/inbox.org")

(defun my/gtd-inbox ()
  "Visit the GTD inbox file."
  (interactive)
  (find-file (expand-file-name "gtd/inbox.org" org-directory)))

;; The fork's leader does not claim C-c g, so the GTD inbox stays one
;; keypress away -- the sole surviving C-c g key of the removed
;; kanban module.
(global-set-key (kbd "C-c g i") #'my/gtd-inbox)

;; --- Projectile Configuration ---
(after! projectile
  (setq projectile-project-search-path '("~/workspace"))
  ;; Hybrid indexing is faster on Linux/openSUSE
  (setq projectile-indexing-method 'hybrid))

;; --- External Services: Expand Paths at the Boundary ---
;; Services outside Emacs receive paths through two gates, and each
;; treats `~' differently:
;;
;;   - The SHELL family (`shell-command', `shell-command-to-string',
;;     `async-shell-command'): bash expands an UNQUOTED ~, but
;;     `shell-quote-argument' escapes it ("\~"), freezing it -- so
;;     callers must `expand-file-name' first (or use `make-temp-file',
;;     which is already absolute) before quoting.
;;
;;   - The NO-SHELL family (`call-process', `call-process-region',
;;     `process-file', `process-file-region', `start-process',
;;     `start-file-process'): no shell at all -- arguments reach the
;;     child verbatim, so a ~ is never expanded.  The mermaid-mode bug
;;     (an input "~/x.mmd" typed into the "f" prompt reaching mmdc
;;     unexpanded -> "Input file ... doesn't exist") was this family;
;;     `my/mermaid--expand-input' (diagrams.el) fixes that call site at
;;     the package's choke point, and the advice below is the
;;     config-wide guarantee for every current and future caller.
;;
;; Relative arguments need no help in either family: the shell and the
;; child process alike resolve them against `default-directory'.

(defun my/expand-tilde-args (args)
  "Expand `~'-prefixed string entries in the argument list ARGS.
Attached as `:filter-args' advice to the shell-less process
primitives, which hand their arguments to the child process
verbatim.  `expand-file-name' also handles `~user'; strings not
starting with ~ (flags, bare program names, absolute paths) pass
through untouched."
  (mapcar (lambda (arg)
            (if (and (stringp arg) (string-prefix-p "~" arg))
                (expand-file-name arg)
              arg))
          args))

(dolist (fn '(call-process call-process-region process-file
              process-file-region start-process start-file-process))
  (advice-remove fn #'my/expand-tilde-args)
  (advice-add fn :filter-args #'my/expand-tilde-args))
