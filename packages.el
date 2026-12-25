;; -*- no-byte-compile: t; -*-
;;; $DOOMDIR/packages.el

;; --- UI & Fonts ---
;; Optimized for Plasma 6 Nerd Fonts
(package! unicode-fonts)

;; --- Diagrams and Charts ---
;;(package! vega-view
;;  :recipe (:host github :repo "applied-science/emacs-vega-view"))

;; LEAN 4 mode
(package! lean4-mode
  :recipe (:host github
           :repo "d-torrance/lean4-mode"
           :files ("*.el" "data")))

;; Mermaid mode
(package! mermaid-mode)

;; JuJutsu support
(package! majutsu :recipe (:host github :repo "0WD0/majutsu"))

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

