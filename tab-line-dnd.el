;;; tab-line-dnd.el --- Drag tabs to other windows and splits -*- lexical-binding: t -*-

;; Copyright (C) 2026 Shinsuke Kurata

;; Author: Shinsuke Kurata
;; URL: https://github.com/kuratas/tab-line-dnd
;; Version: 0.1.0
;; Package-Requires: ((emacs "30.1"))
;; Keywords: convenience, frames, mouse
;; SPDX-License-Identifier: GPL-3.0-or-later

;; This program is free software; you can redistribute it and/or modify
;; it under the terms of the GNU General Public License as published by
;; the Free Software Foundation, either version 3 of the License, or
;; (at your option) any later version.

;; This program is distributed in the hope that it will be useful,
;; but WITHOUT ANY WARRANTY; without even the implied warranty of
;; MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
;; GNU General Public License for more details.

;; You should have received a copy of the GNU General Public License
;; along with this program.  If not, see <https://www.gnu.org/licenses/>.

;;; Commentary:

;; With `tab-line-dnd-mode', a tab of the built-in `tab-line-mode' can be
;; dragged to another window.  Dropping it near an edge splits that window,
;; dropping it in the middle moves the tab there.  A highlight shows where the
;; tab will go.
;;
;; `tab-line-dnd-read-target' and `tab-line-dnd-drop' let other commands offer
;; the same gesture, for example to drag files out of a file tree.

;;; Code:

(require 'seq)
(require 'tab-line)

(defgroup tab-line-dnd nil
  "Drag tabs to other windows and splits."
  :group 'tab-line
  :prefix "tab-line-dnd-")

(defcustom tab-line-dnd-min-split-width 40
  "Windows this wide or narrower are not split side by side."
  :type 'natnum)

(defcustom tab-line-dnd-min-split-height 12
  "Windows this high or lower are not split one above the other."
  :type 'natnum)

(defcustom tab-line-dnd-labels
  '((left . "← Split left") (right . "Split right →")
    (above . "↑ Split above") (below . "↓ Split below")
    (center . "Open here"))
  "Text shown in the highlight for each place to drop."
  :type '(alist :key-type (choice (const left) (const right) (const above)
                                  (const below) (const center))
                :value-type string))

(defcustom tab-line-dnd-drop-functions nil
  "Functions called with a buffer after it was dropped into a window."
  :type 'hook)

(defface tab-line-dnd-highlight '((t :inherit region :weight bold))
  "Face of the highlight that shows where a tab will go.")

(defface tab-line-dnd-border '((t :inherit cursor))
  "Face whose background is the border color of the highlight.")

;;; Choosing where to drop

(defun tab-line-dnd--mouse (frame)
  "Return the mouse position in pixels in FRAME as (X . Y), or nil."
  (pcase-let ((`(,under ,x . ,y) (mouse-pixel-position)))
    (cond ((not x) nil)
          ((eq under frame) (cons x y))
          ;; The mouse is over the highlight
          ((eq (frame-parent under) frame)
           (pcase-let ((`(,left . ,top) (frame-position under)))
             (cons (+ left x) (+ top y)))))))

(defun tab-line-dnd--target-at (x y source)
  "Return the target at pixel X, Y in the frame of the window SOURCE.
See `tab-line-dnd-read-target' for the value."
  (when-let*
      ((window (seq-find
                (lambda (w)
                  (pcase-let ((`(,left ,top ,right ,bottom) (window-pixel-edges w)))
                    (and (<= left x) (< x right) (<= top y) (< y bottom)
                         (not (window-parameter w 'window-side))
                         (not (window-dedicated-p w)))))
                (window-list (window-frame source) 'nomini))))
    (pcase-let* ((`(,left ,top ,right ,bottom) (window-pixel-edges window))
                 (rx (/ (- x left) (float (- right left))))
                 (ry (/ (- y top) (float (- bottom top))))
                 (`(,distance . ,edge)
                  (car (sort `((,rx . left) (,(- 1 rx) . right)
                               (,ry . above) (,(- 1 ry) . below))
                             :key #'car)))
                 (side (if (and (>= (- y top) (window-tab-line-height window))
                                (< distance 0.25)
                                (if (memq edge '(left right))
                                    (> (window-total-width window)
                                       tab-line-dnd-min-split-width)
                                  (> (window-total-height window)
                                     tab-line-dnd-min-split-height)))
                           edge
                         'center)))
      (unless (and (eq side 'center) (eq window source))
        (cons window side)))))

(defun tab-line-dnd--make-frame (parent)
  "Return a hidden child frame of PARENT for the highlight."
  (let* ((buffer (get-buffer-create " *tab-line-dnd*"))
         (border (face-background 'tab-line-dnd-border parent t))
         (after-make-frame-functions nil)
         (frame (make-frame
                 `((parent-frame . ,parent) (minibuffer . nil) (visibility . nil)
                   (undecorated . t) (no-accept-focus . t) (no-focus-on-map . t)
                   (unsplittable . t) (no-other-frame . t)
                   (min-width . 0) (min-height . 0)
                   (left-fringe . 0) (right-fringe . 0) (right-divider-width . 0)
                   (vertical-scroll-bars . nil) (horizontal-scroll-bars . nil)
                   (internal-border-width . 2) (child-frame-border-width . 2)
                   (menu-bar-lines . 0) (tool-bar-lines . 0)
                   (tab-bar-lines . 0) (tab-bar-lines-keep-state . t)
                   (background-color . ,(face-background 'tab-line-dnd-highlight parent t))
                   (desktop-dont-save . t)))))
    (set-face-background 'child-frame-border border frame)
    (set-face-background 'internal-border border frame)
    (with-current-buffer buffer
      (setq mode-line-format nil header-line-format nil tab-line-format nil
            cursor-type nil))
    (set-window-buffer (frame-root-window frame) buffer)
    frame))

(defun tab-line-dnd--show (frame target)
  "Cover the area that TARGET stands for with FRAME."
  (pcase-let* ((`(,window . ,side) target)
               (`(,left ,top ,right ,bottom) (window-pixel-edges window))
               (top (+ top (window-tab-line-height window)))
               (width (- right left))
               (height (- bottom top))
               (text (alist-get side tab-line-dnd-labels "")))
    (pcase side
      ('left (setq width (/ width 2)))
      ('right (setq left (+ left (/ width 2)) width (- width (/ width 2))))
      ('above (setq height (/ height 2)))
      ('below (setq top (+ top (/ height 2)) height (- height (/ height 2)))))
    (with-current-buffer (window-buffer (frame-root-window frame))
      (erase-buffer)
      (insert (propertize "\n" 'line-height
                          (max 1 (- (/ height 2) (frame-char-height frame))))
              (propertize " " 'display
                          `(space :align-to (- center ,(/ (string-width text) 2))))
              (propertize text 'face 'tab-line-dnd-highlight))
      (goto-char (point-min)))
    ;; The size does not include the border
    (set-frame-size frame (- width 4) (- height 4) t)
    (set-frame-position frame left top)
    (make-frame-visible frame)))

(defun tab-line-dnd-read-target (source)
  "Follow the mouse until its button is released, and return the drop target.
Call this from a command bound to a down-mouse-1 event in the window SOURCE.
The value is (WINDOW . SIDE), where SIDE is `left', `right', `above', `below'
or `center', or nil if there is nothing to do.  Escape and \\`C-g' cancel.
In a terminal this returns nil at once.

When the button is released in SOURCE without choosing a target, the event is
left for the command that would normally handle it."
  (when (display-graphic-p (window-frame source))
    (let* ((echo-keystrokes 0)
           ;; Otherwise moving over a blank area reports nothing
           (mouse-fine-grained-tracking t)
           (parent (window-frame source))
           (at-mouse (lambda ()
                       (when-let* ((mouse (tab-line-dnd--mouse parent)))
                         (tab-line-dnd--target-at (car mouse) (cdr mouse) source))))
           frame target shown cancelled event)
      (unwind-protect
          (track-mouse
            (setq track-mouse 'dragging)
            (while (progn
                     (setq event (let ((inhibit-quit t)) (read-event)))
                     (not (and (consp event) (eq (event-basic-type event) 'mouse-1))))
              (setq quit-flag nil)
              (cond
               ((memq event '(escape ?\e ?\C-g)) (setq cancelled t target nil))
               ((and (mouse-movement-p event) (not cancelled))
                (setq target (funcall at-mouse))))
              (unless (equal target shown)
                (setq shown target)
                (if target
                    (tab-line-dnd--show
                     (or frame (setq frame (tab-line-dnd--make-frame parent))) target)
                  (when frame (make-frame-invisible frame t)))))
            ;; A quick drag can end before its last movement is reported
            (unless cancelled (setq target (funcall at-mouse))))
        (when frame (delete-frame frame t)))
      (cond (target)
            (cancelled nil)
            ((eq (posn-window (event-end event)) source)
             (push event unread-command-events)
             nil)))))

;;; Dropping

(defun tab-line-dnd-drop (buffer target)
  "Show BUFFER at TARGET, select its window and return it.
TARGET is a value of `tab-line-dnd-read-target'."
  (pcase-let* ((`(,window . ,side) target)
               (new (if (eq side 'center) window (split-window window nil side))))
    (select-window new)
    (set-window-buffer new buffer)
    (unless (eq side 'center)
      ;; A new window starts with the tabs of the one it was split from
      (set-window-prev-buffers new nil)
      (set-window-next-buffers new nil)
      (set-window-parameter new 'tab-line-buffers nil))
    (run-hook-with-args 'tab-line-dnd-drop-functions buffer)
    new))

(defun tab-line-dnd--move (buffer source before target)
  "Move the tab of BUFFER from the window SOURCE to TARGET.
SOURCE goes back to the buffer BEFORE if it has a tab.  Without any other tab,
SOURCE is deleted, unless it was itself split."
  (let ((others (remq buffer (with-selected-window source
                               (funcall tab-line-tabs-function)))))
    (tab-line-dnd-drop buffer target)
    (cond (others
           (set-window-buffer source (if (memq before others) before (car (last others))))
           (set-window-prev-buffers
            source (assq-delete-all buffer (window-prev-buffers source)))
           (set-window-next-buffers source (remq buffer (window-next-buffers source))))
          ((not (eq source (car target)))
           (delete-window source)))))

(defun tab-line-dnd-select-tab (event)
  "Select the tab at EVENT, and move it if the mouse is dragged from there."
  (interactive "e")
  (let* ((source (posn-window (event-start event)))
         (before (window-buffer source)))
    (tab-line-select-tab event)
    (when-let* (;; Other functions list the same tabs in every window
                ((memq tab-line-tabs-function '(tab-line-tabs-fixed-window-buffers
                                                tab-line-tabs-window-buffers)))
                ((not (window-dedicated-p source)))
                (buffer (window-buffer source))
                (target (tab-line-dnd-read-target source)))
      (tab-line-dnd--move buffer source before target))))

;;;###autoload
(define-minor-mode tab-line-dnd-mode
  "Drag tabs of the tab line to other windows and splits."
  :global t
  (keymap-set tab-line-tab-map "<tab-line> <down-mouse-1>"
              (if tab-line-dnd-mode #'tab-line-dnd-select-tab #'tab-line-select-tab)))

(provide 'tab-line-dnd)
;;; tab-line-dnd.el ends here
