;;; hydra/config.el --- Second Brain hydra menu -*- lexical-binding: t; -*-

;; Define missing org-capture-contacts function
(defun org-capture-contacts ()
  "Create a new contact entry."
  (interactive)
  (org-capture nil "c"))

;; Main Second Brain Hydra
(defhydra second-brain-hydra (:hint nil :exit t)
  "
Second Brain Menu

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

;; Global keybinding for the Second Brain hydra
(global-set-key (kbd "C-c b") 'second-brain-hydra/body)