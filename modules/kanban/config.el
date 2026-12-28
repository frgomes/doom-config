;;; kanban.el - GTD configuration
;;
;; Pure core-org GTD: capture templates, agenda files, refile targets,
;; GTD agenda settings and the C-c g keys.  The kanban board
;; (org-kanban) and the grouped agenda (org-super-agenda) were pruned
;; 2026-12-28 -- neither package was ever loadable (org-kanban's
;; package! died with the org-roam/second-brain stack in cd8e648;
;; org-super-agenda was only ever referenced, never declared), so both
;; after! blocks -- with their org-todo-keywords and "g" agenda view --
;; were dead code.  The gtd/*.org files use plain headlines and
;; timestamps, so nothing needed them.

;; GTD capture templates
(after! org-capture
  (setq org-capture-templates
        '(("i" "Inbox" entry (file+headline "~/Documents/org/gtd/inbox.org" "Inbox")
           "* %?\n%U\n%i\n%a")
          ("t" "Task" entry (file+headline "~/Documents/org/gtd/tasks.org" "Tasks")
           "* TODO %?\n%U")
          ("p" "Project" entry (file+headline "~/Documents/org/gtd/projects.org" "Projects")
           "* PROJECT %?\n%U\n** NEXT Initial task")
          ("m" "Meeting" entry (file+headline "~/Documents/org/gtd/meetings.org" "Meetings")
           "* %? :meeting:\n%U\n** Attendees\n** Agenda\n** Notes\n** Action Items"))))

;; Org agenda settings
(setq org-agenda-files
      '("~/Documents/org/gtd/inbox.org"
        "~/Documents/org/gtd/tasks.org"
        "~/Documents/org/gtd/projects.org"
        "~/Documents/org/gtd/meetings.org"
        "~/Documents/org/kanban/"))

;; Refile targets
(setq org-refile-targets
      '(("~/Documents/org/gtd/tasks.org" :maxlevel . 3)
        ("~/Documents/org/gtd/projects.org" :maxlevel . 3)
        ("~/Documents/org/gtd/someday.org" :level . 1)))

;; GTD settings
(setq org-agenda-skip-scheduled-if-done t)
(setq org-agenda-skip-deadline-if-done t)
(setq org-agenda-include-deadlines t)
(setq org-deadline-warning-days 14)

;; Keybindings for GTD (C-c g prefix)
(global-set-key (kbd "C-c g a") #'org-agenda)            ; GTD agenda
(global-set-key (kbd "C-c g i") (lambda () (interactive)
                                   (find-file "~/Documents/org/gtd/inbox.org")))
(global-set-key (kbd "C-c g c") #'org-capture)           ; Quick capture
