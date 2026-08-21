import { useState } from 'react';
import type { FormEvent } from 'react';

import { defineRole } from '../api';
import { validateNewRoleName } from '../permissions';
import { Dialog } from '../../components/common/Dialog';
import { isApiError } from '../../types/api';
import styles from './Admin.module.css';

interface DefineRoleDialogProps {
  onClose: () => void;
  onDefined: () => void;
}

/**
 * Defines a new application role.
 *
 * The road. namespace is rejected before submitting. The server refuses it too (spec-patch-06 rule
 * 5) and that refusal is the control -- this is the convenience layer catching it a round-trip
 * earlier, worded closely enough to the server's message that the two do not read as different
 * rules.
 */
export function DefineRoleDialog({ onClose, onDefined }: DefineRoleDialogProps) {
  const [roleName, setRoleName] = useState('');
  const [displayName, setDisplayName] = useState('');
  const [description, setDescription] = useState('');
  const [error, setError] = useState<string | null>(null);
  const [submitting, setSubmitting] = useState(false);

  async function handleSubmit(event: FormEvent) {
    event.preventDefault();

    const invalid = validateNewRoleName(roleName);
    if (invalid !== null) {
      setError(invalid);
      return;
    }

    setSubmitting(true);
    setError(null);
    try {
      await defineRole({
        role_name: roleName.trim(),
        display_name: displayName.trim(),
        description: description.trim()
      });
      onDefined();
    } catch (caught) {
      setError(isApiError(caught) ? caught.message : 'The role could not be created.');
    } finally {
      setSubmitting(false);
    }
  }

  return (
    <Dialog
      open
      onOpenChange={(open) => {
        if (!open) onClose();
      }}
      width="32rem"
      title="Define a role"
      preventDismiss={submitting}
    >
      <h3 className={styles.dialogHeading}>Define a role</h3>
      <p className={`muted ${styles.dialogSub}`}>
        A new role starts with no permissions. Attaching them is a deployment change today.
      </p>

      <form onSubmit={(e) => void handleSubmit(e)}>
        <label className={styles.field}>
          <span>Identifier</span>
          <input
            value={roleName}
            onChange={(e) => setRoleName(e.target.value)}
            placeholder="clerk"
            disabled={submitting}
            autoFocus
          />
        </label>

        <label className={styles.field}>
          <span>
            Display name <span className={styles.optional}>optional</span>
          </span>
          <input
            value={displayName}
            onChange={(e) => setDisplayName(e.target.value)}
            placeholder="Clerk"
            disabled={submitting}
          />
        </label>

        <label className={styles.field}>
          <span>
            Description <span className={styles.optional}>optional</span>
          </span>
          <textarea
            value={description}
            onChange={(e) => setDescription(e.target.value)}
            rows={3}
            disabled={submitting}
          />
        </label>

        {error !== null ? <p className="notice notice--error">{error}</p> : null}

        <div className={styles.formActions}>
          <button
            className="button secondary"
            type="button"
            onClick={onClose}
            disabled={submitting}
          >
            Cancel
          </button>
          <button className="button" type="submit" disabled={submitting}>
            {submitting ? 'Creating…' : 'Create role'}
          </button>
        </div>
      </form>
    </Dialog>
  );
}
