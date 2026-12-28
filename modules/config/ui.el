;;; modules/config/ui.el -*- lexical-binding: t; -*-
;; Identity and UI basics: git-derived user identity, theme, line
;; numbers, Nerd Fonts setup for Plasma 6.

;; --- Identity ---
;; --- Identity (Dynamic from Git) ---
(setq user-full-name
      (shell-command-to-string "git config --get user.name | tr -d '\\n'"))

(setq user-mail-address
      (shell-command-to-string "git config --get user.email | tr -d '\\n'"))

;; --- UI & Fonts ---
(setq doom-theme 'doom-one)
(setq display-line-numbers-type t)

;; Standards for Plasma 6 (Using Nerd Fonts)
;; Ensure you've run M-x nerd-icons-install-fonts
(after! unicode-fonts
  (unicode-fonts-setup))
