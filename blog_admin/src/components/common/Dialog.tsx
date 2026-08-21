import * as RadixDialog from '@radix-ui/react-dialog';
import type { ReactNode } from 'react';

import styles from './Dialog.module.css';

// Shared modal primitive. Lived under src/calendar/components/ until the authorisation UI needed
// one too; moved here rather than copied, because two dialogs with two focus-trap behaviours is
// how the accessible one stops being the one people use.
//
// Radix rather than hand-rolled: focus trap, focus restoration, Esc, aria-modal and scroll lock are
// genuinely hard, and calendar-ui-design-spec-v1.md section 12 settled it as the one dependency
// worth adding.

interface DialogProps {
  open: boolean;
  onOpenChange: (open: boolean) => void;
  width: '32rem' | '40rem' | '26rem';
  title: string;
  onBack?: () => void;
  hideClose?: boolean;
  preventDismiss?: boolean;
  children: ReactNode;
}

export function Dialog({
  open,
  onOpenChange,
  width,
  title,
  onBack,
  hideClose,
  preventDismiss,
  children
}: DialogProps) {
  function guardedChange(next: boolean) {
    if (!next && preventDismiss) {
      return;
    }
    onOpenChange(next);
  }

  return (
    <RadixDialog.Root open={open} onOpenChange={guardedChange}>
      <RadixDialog.Portal>
        <RadixDialog.Overlay className={styles.overlay}>
          <RadixDialog.Content
            className={styles.content}
            style={{ maxWidth: width }}
            onEscapeKeyDown={(e) => {
              if (preventDismiss) e.preventDefault();
            }}
            onInteractOutside={(e) => {
              if (preventDismiss) e.preventDefault();
            }}
          >
            <RadixDialog.Title asChild>
              <span
                style={{
                  position: 'absolute',
                  width: 1,
                  height: 1,
                  overflow: 'hidden',
                  clip: 'rect(0 0 0 0)'
                }}
              >
                {title}
              </span>
            </RadixDialog.Title>
            {!hideClose ? (
              <div className={styles.head}>
                <RadixDialog.Close asChild>
                  <button
                    className={styles.close}
                    type="button"
                    aria-label="Close"
                    disabled={preventDismiss}
                  >
                    &times;
                  </button>
                </RadixDialog.Close>
              </div>
            ) : null}
            {onBack ? (
              <button className={styles.back} type="button" onClick={onBack}>
                &lsaquo; Back
              </button>
            ) : null}
            {children}
          </RadixDialog.Content>
        </RadixDialog.Overlay>
      </RadixDialog.Portal>
    </RadixDialog.Root>
  );
}
