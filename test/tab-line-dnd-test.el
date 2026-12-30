;;; tab-line-dnd-test.el --- Tests -*- lexical-binding: t -*-

;; Run: emacs --batch -L . -l test/tab-line-dnd-test.el -f ert-run-tests-batch-and-exit

(require 'ert)
(require 'tab-line-dnd)

(defmacro tab-line-dnd-test-with-tabs (&rest body)
  "Run BODY with the tabs `a' and `b' in the only window, `w', showing `b'."
  `(let ((a (generate-new-buffer "a")) (b (generate-new-buffer "b"))
         (tab-line-dnd-min-split-width 10) (tab-line-dnd-min-split-height 4))
     (unwind-protect
         (save-window-excursion
           (delete-other-windows)
           (let ((w (selected-window)))
             (set-window-buffer w a)
             (set-window-prev-buffers w nil)
             (set-window-next-buffers w nil)
             (set-window-parameter w 'tab-line-buffers nil)
             (set-window-buffer w b)
             ,@body))
       (kill-buffer a)
       (kill-buffer b))))

(defun tab-line-dnd-test-tabs (window)
  (with-selected-window window (funcall tab-line-tabs-function)))

(ert-deftest tab-line-dnd-test-split-own-window ()
  (tab-line-dnd-test-with-tabs
   (should (equal (list a b) (tab-line-dnd-test-tabs w)))
   (tab-line-dnd--move b w a (cons w 'right))
   (should (equal (list b) (tab-line-dnd-test-tabs (selected-window))))
   (should (eq (window-in-direction 'right w) (selected-window)))
   (should (equal (list a) (tab-line-dnd-test-tabs w)))))

(ert-deftest tab-line-dnd-test-move-last-tab-closes-window ()
  (tab-line-dnd-test-with-tabs
   (tab-line-dnd--move b w a (cons w 'right))
   (let ((right (selected-window)))
     (tab-line-dnd--move b right b (cons w 'center))
     (should-not (window-live-p right))
     (should (equal (list a b) (tab-line-dnd-test-tabs w))))))

(ert-deftest tab-line-dnd-test-split-with-only-tab-keeps-both ()
  (tab-line-dnd-test-with-tabs
   (tab-line-dnd--move b w a (cons w 'right))
   (let ((right (selected-window)))
     (tab-line-dnd--move b right b (cons right 'below))
     (should (window-live-p right))
     (should (eq b (window-buffer right)))
     (should (eq b (window-buffer))))))

(ert-deftest tab-line-dnd-test-hook ()
  (tab-line-dnd-test-with-tabs
   (let* (dropped
          (tab-line-dnd-drop-functions (list (lambda (buffer) (push buffer dropped)))))
     (tab-line-dnd-drop a (cons w 'center))
     (should (equal (list a) dropped)))))

(ert-deftest tab-line-dnd-test-targets ()
  (tab-line-dnd-test-with-tabs
   (pcase-let* ((other (split-window w nil 'right))
                (`(,l ,top ,r ,bottom) (window-pixel-edges other))
                (x (/ (+ l r) 2)) (y (/ (+ top bottom) 2)))
     (cl-flet ((at (x y) (tab-line-dnd--target-at x y w)))
       (should (equal (cons other 'center) (at x y)))
       (should (equal (cons other 'left) (at (1+ l) y)))
       (should (equal (cons other 'right) (at (1- r) y)))
       (should (equal (cons other 'below) (at x (1- bottom))))
       (should (equal (cons w 'left) (at 0 y)))
       (should-not (at (/ l 2) y))
       (let ((tab-line-dnd-min-split-width 1000))
         (should (equal (cons other 'center) (at (1+ l) y))))
       (set-window-dedicated-p other t)
       (should-not (at x y))
       (set-window-dedicated-p other nil)
       (set-window-parameter other 'window-side 'right)
       (should-not (at x y))
       (set-window-parameter other 'window-side nil)))))

(ert-deftest tab-line-dnd-test-mode ()
  (cl-flet ((command () (keymap-lookup tab-line-tab-map "<tab-line> <down-mouse-1>")))
    (tab-line-dnd-mode 1)
    (should (eq (command) 'tab-line-dnd-select-tab))
    (tab-line-dnd-mode -1)
    (should (eq (command) 'tab-line-select-tab))))

;;; tab-line-dnd-test.el ends here
