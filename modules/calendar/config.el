;; -*- lexical-binding: t; -*-
;;; calendar.el - Calendar configuration

;; org-caldav configuration
(after! org-caldav
  (setq org-caldav-url "https://your-provider.com/caldav/")
  (setq org-caldav-calendar-id "personal")
  (setq org-caldav-inbox "~/Documents/org/calendars/inbox.org")
  (setq org-caldav-files '("~/Documents/org/calendars/personal.org"))
  (setq org-caldav-sync-changes-to-org t)
  (setq org-caldav-save-buffers nil))  ; Don't prompt to save

;; Calendar display settings
(setq calendar-week-start-day 1)  ; Start week on Monday
(setq calendar-mark-diary-entries-flag t)

;; Diary integration with org-mode
(setq org-agenda-include-diary t)

;; Calendar holidays
(setq calendar-holidays
      '((holiday-fixed 1 1 "New Year's Day")
        (holiday-fixed 2 14 "Valentine's Day")
        (holiday-fixed 4 1 "April Fools' Day")
        (holiday-fixed 12 25 "Christmas")
        (holiday-float 11 4 4 "Thanksgiving")
        (holiday-float 9 1 1 "Labor Day")
        (holiday-float 10 2 2 "Columbus Day")
        (holiday-float 1 1 3 "Martin Luther King Jr. Day")
        (holiday-float 2 3 1 "Presidents' Day")
        (holiday-float 5 1 1 "Memorial Day")))

;; Keybindings for calendar (C-c a prefix for agenda/calendar)
(global-set-key (kbd "C-c a c") #'calendar)              ; Calendar view
(global-set-key (kbd "C-c a s") #'org-caldav-sync)       ; CalDAV sync