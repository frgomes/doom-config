;;; $DOOMDIR/config.el -*- lexical-binding: t; -*-

;; Thin shell: everything thematic lives under modules/.  The split
;; happened 2026-12-28 when this file outgrew ~1000 lines; the sections
;; moved verbatim into modules/config/{ui,diagrams,obsidian,lsp,tools}.el.
;;
;; Load order matters:
;;   diagrams before obsidian -- the mindmap generator calls the
;;     Mermaid renderer defined there;
;;   lsp before hydra -- the C-c L hydra heads call into the LSP
;;     installer functions (lambdas, so technically order-free, but
;;     loading the definitions first keeps the menu honest mid-reload).

;; --- Module & Secret Loading ---
(when (file-exists-p! "secret.el" doom-user-dir)
  (load! "secret"))

;; Modularizing configs for better Dotfile maintenance
(load! "modules/config/ui")
(load! "modules/config/diagrams")
(load! "modules/config/obsidian")
(load! "modules/config/lsp")
(load! "modules/config/tools")
(load! "modules/contacts/config")
(load! "modules/calendar/config")
(load! "modules/kanban/config")
(load! "modules/hydra/config")

;; --- Custom File Redirection ---
;; Keeps this config.el clean from GUI-generated noise
(setq custom-file (expand-file-name "custom.el" doom-user-dir))
(when (file-exists-p custom-file)
  (load custom-file))

;; --- Keybindings ---
(map! :leader
      (:prefix ("s" . "search")
       :desc "Ripgrep Menu"   "R" #'rg-menu))
