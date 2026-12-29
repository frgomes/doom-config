;;; modules/config/tools.el -*- lexical-binding: t; -*-
;; Tool settings: ripgrep, Scala/Metals, Org agenda and Projectile.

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
