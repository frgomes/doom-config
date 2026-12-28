;;; modules/config/tools.el -*- lexical-binding: t; -*-
;; Tool settings: ripgrep, Scala/Metals, Claude/Aider IDE, Org agenda
;; and Projectile.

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
;; Java 11 symlink for Scala/Metals compatibility (openSUSE path)
(after! scala
  (setq lsp-metals-java-home "~/tools/jdk-11"))

;; AI Integration (Claude/Aider)
(after! claude-code-ide
  (setq claude-code-ide-model "claude-3-5-sonnet-latest"))

;; --- Org (Obsidian) ---
(setq org-directory "~/Documents/org/")

;; Agenda Logic: only active TODO sources, kept lean for performance
(setq org-agenda-files
      (list (expand-file-name "todo.org" org-directory)
            (expand-file-name "gtd/inbox.org" org-directory)
            (expand-file-name "gtd/kanban.org" org-directory)))

;; --- Projectile Configuration ---
(after! projectile
  (setq projectile-project-search-path '("~/projects" "~/dotfiles"))
  ;; Hybrid indexing is faster on Linux/openSUSE
  (setq projectile-indexing-method 'hybrid))
