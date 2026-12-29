;; -*- no-byte-compile: t; -*-
;;; $DOOMDIR/packages.el

;; --- Diagrams and Charts ---
;; (unicode-fonts comes from doom+'s ui/unicode module, which pins it;
;; vega-view was dropped -- diagrams.el renders via the vl-convert binary.)

;; LEAN 4 mode
(package! lean4-mode
  :recipe (:host github
           :repo "d-torrance/lean4-mode"
           :files ("*.el" "data")))

;; Mermaid mode
(package! mermaid-mode)

;; JuJutsu support
(package! majutsu :recipe (:host github :repo "0WD0/majutsu"))

;; --- Keybinding Hydras ---
;; modules/hydra/config.el defines defhydra forms; hydra previously
;; arrived only as a transitive dep of treemacs -- declare it.
(package! hydra)

;; --- Search & Refactor ---
;; This provides the 'rg' command and the wgrep-compatible search buffer
(package! rg)

;; --- Knowledge Management & Contacts ---
(package! org-vcard)  ; vCard import/export
(package! ebdb)       ; Modern contact database
(package! org-caldav) ; Sync with your Google/Nextcloud calendars

;; --- Obsidian Vault ---
(package! obsidian) ;; Emacs front-end for the Obsidian vault (links/backlinks/tags)
(package! xeft      ;; Xapian-backed full-text search over the vault (not on MELPA)
  :recipe (:host github :repo "casouri/xeft"))

