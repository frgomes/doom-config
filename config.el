;;; $DOOMDIR/config.el -*- lexical-binding: t; -*-

;; Thin shell: everything thematic lives under
;; modules/config/{ui,diagrams,obsidian,lsp,tools}.el.
;;
;; Load order matters:
;;   diagrams before obsidian -- the mindmap generator calls the
;;     Mermaid renderer defined there (runtime call from a lazy
;;     use-package block -- technically order-free, but loading the
;;     definitions first keeps the menu honest mid-reload);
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
(load! "modules/hydra/config")

;; --- Custom File ---
;; Owned by Doom core: it setqs custom-file to <doom-user-dir>/custom.el
;; and loads it after this file (with noerror handling).  Re-setting the
;; variable here would break core's eq-guard and swap in a plain load.

;; --- Keybindings ---
(map! :leader
      (:prefix ("s" . "search")
       :desc "Ripgrep Menu"   "R" #'rg-menu))
