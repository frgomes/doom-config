;;; hydra/config.el --- Obsidian hydra menu -*- lexical-binding: t; -*-

;; Define missing org-capture-contacts function
(defun org-capture-contacts ()
  "Create a new contact entry."
  (interactive)
  (org-capture nil "c"))

;; Main Obsidian Hydra
(defhydra obsidian-hydra (:hint nil :exit t)
  "
Obsidian Menu

CONTACTS               CALENDAR               GTD/KANBAN           MIND MAPS
  c c: create            a c: calendar view     g a: agenda          m g: from note
  c i: import vCard      a s: sync CalDAV       g i: inbox           m p: render PNG
  c e: export vCard      a o: org calendar      g c: capture         m s: render SVG
  c s: search                                   g k: kanban view     m o: open directory

QUIT
  q: quit hydra
"
  ("q" nil :exit t)

  ;; Contacts - prefix c
  ("c c" org-capture-contacts)
  ("c i" org-vcard-import)
  ("c e" org-vcard-export)
  ("c s" ebdb)

  ;; Calendar - prefix a
  ("a c" calendar)
  ("a s" caldav-sync)
  ("a o" org-calendar-view)

  ;; GTD/Kanban - prefix g
  ("g a" org-agenda)
  ("g i" (lambda () (interactive) (find-file "~/Documents/org/gtd/inbox.org")))
  ("g c" org-capture)
  ("g k" (lambda () (interactive) (find-file "~/Documents/org/gtd/kanban.org") (org-kanban-mode 1)))

  ;; Mind Maps - prefix m (in-note Mermaid mind maps; the org-mind-map
  ;; Graphviz experiment is retired -- generators live in config.el)
  ("m g" my/obsidian-mindmap-from-note)
  ("m p" my/markdown-mermaid-view-png)
  ("m s" my/markdown-mermaid-view-svg)
  ("m o" (lambda () (interactive) (find-file "~/Documents/org/mindmaps/"))))

;; Global keybinding for the Obsidian hydra
(global-set-key (kbd "C-c b") 'obsidian-hydra/body)

;; LSP Servers Hydra -- ensure-or-install the language servers Eglot can
;; use.  Every head calls `my/lsp-ensure-or-prompt' (config.el) with the
;; server's canonical major mode: when the binary is on PATH, Eglot
;; starts; when it is missing, the matching emacs_lsp_* script (all of
;; them on PATH -- see `my/lsp-scripts-dir') runs in the background and
;; Eglot starts itself when the installer exits cleanly.  "a" runs every
;; missing installer at once, no prompts.
(defhydra my/lsp-hydra (:hint nil :exit t)
  "
LSP Servers -- ensure Eglot, install via emacs_lsp_* when missing

  b bash          f fortran       m markdown      t typescript
  c css           g graphql       p php           v vim
  d dockerfile    h html          r purescript    w vue
  e elm           j json          y yaml          P python

  C cmake         H hdl (VHDL/Verilog)
  a install ALL missing servers
  q quit

  (`my/lsp-server-map' in config.el is the single source of truth)
"
  ("q" nil :exit t)
  ("a" my/lsp--install-all-missing)
  ("b" (lambda () (interactive) (my/lsp-ensure-or-prompt 'bash-ts-mode)))
  ("c" (lambda () (interactive) (my/lsp-ensure-or-prompt 'css-ts-mode)))
  ("d" (lambda () (interactive) (my/lsp-ensure-or-prompt 'dockerfile-ts-mode)))
  ("e" (lambda () (interactive) (my/lsp-ensure-or-prompt 'elm-mode)))
  ("f" (lambda () (interactive) (my/lsp-ensure-or-prompt 'fortran-mode)))
  ("g" (lambda () (interactive) (my/lsp-ensure-or-prompt 'graphql-mode)))
  ("h" (lambda () (interactive) (my/lsp-ensure-or-prompt 'html-ts-mode)))
  ("j" (lambda () (interactive) (my/lsp-ensure-or-prompt 'json-ts-mode)))
  ("m" (lambda () (interactive) (my/lsp-ensure-or-prompt 'markdown-mode)))
  ("p" (lambda () (interactive) (my/lsp-ensure-or-prompt 'php-mode)))
  ("r" (lambda () (interactive) (my/lsp-ensure-or-prompt 'purescript-mode)))
  ("t" (lambda () (interactive) (my/lsp-ensure-or-prompt 'typescript-ts-mode)))
  ("v" (lambda () (interactive) (my/lsp-ensure-or-prompt 'vimscript-mode)))
  ("w" (lambda () (interactive) (my/lsp-ensure-or-prompt 'vue-mode)))
  ("y" (lambda () (interactive) (my/lsp-ensure-or-prompt 'yaml-mode)))
  ("C" (lambda () (interactive) (my/lsp-ensure-or-prompt 'cmake-ts-mode)))
  ("H" (lambda () (interactive) (my/lsp-ensure-or-prompt 'vhdl-mode)))
  ("P" (lambda () (interactive) (my/lsp-ensure-or-prompt 'python-mode))))

;; Global keybinding for the LSP hydra (C-c b is taken by obsidian-hydra)
(global-set-key (kbd "C-c L") 'my/lsp-hydra/body)