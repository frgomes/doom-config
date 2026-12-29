;;; modules/config/ui.el -*- lexical-binding: t; -*-
;; Identity and UI basics: git-derived user identity, theme, and Nerd
;; Fonts setup for Plasma 6.

;; --- Identity (Dynamic from Git) ---
;; Resolve from git (the launch directory's repo first, then global),
;; falling back to explicit defaults when git has no value for a key.
(defun my/git-identity-value (key default)
  "Return `git config --get KEY', trimmed, or DEFAULT when empty."
  (let ((value (string-trim
                (shell-command-to-string (format "git config --get %s" key)))))
    (if (string-empty-p value) default value)))

(setq user-full-name (my/git-identity-value "user.name" "nobody")
      user-mail-address (my/git-identity-value "user.email" "nobody@example.com"))

;; --- UI & Fonts ---
(setq doom-theme 'doom-one)

;; Standards for Plasma 6 (Using Nerd Fonts)
;; Ensure you've run M-x nerd-icons-install-fonts
(after! unicode-fonts
  (unicode-fonts-setup))
