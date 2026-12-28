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
;; JAVA_HOME set alongside it); the old hardcoded ~/tools/jdk-11 symlink
;; is gone, and `lsp-metals-java-home' was dead anyway -- nothing in the
;; doom+ scala module or lsp reads it.  When java is missing, fail with
;; a clear error instead of letting Metals die cryptically.
(after! scala
  (unless (executable-find "java")
    (error "Scala/Metals: no `java' on PATH -- run `mise use java@lts' or set JAVA_HOME")))

;; --- Org (Obsidian) ---
(setq org-directory "~/Documents/org/")

;; Agenda Logic: only active TODO sources, kept lean for performance.
;; NOTE: modules/kanban (loaded later) overrides this with the full GTD
;; list at load time; this remains as the fallback should it be disabled.
;; Pruned 2026-12-28: todo.org and gtd/kanban.org never existed here.
(setq org-agenda-files
      (list (expand-file-name "gtd/inbox.org" org-directory)))

;; --- Projectile Configuration ---
(after! projectile
  (setq projectile-project-search-path '("~/projects" "~/dotfiles"))
  ;; Hybrid indexing is faster on Linux/openSUSE
  (setq projectile-indexing-method 'hybrid))
