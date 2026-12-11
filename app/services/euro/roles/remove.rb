# frozen_string_literal: true

module Euro
  module Roles
    # Takes a role away; the row stays for the history. A country TO with regional TOs is refused
    # (:has_regionals): they are removed or moved first.
    class Remove
      def self.call(by:, role:)
        return :has_regionals if role.regionals.active.exists?

        finish(by: by, role: role)
        true
      end

      # Ends one role, whatever is under it: audited, and its holder told unless `tell` is false.
      def self.finish(by:, role:, tell: true)
        # No validations: an account being deleted must never be held back by an old row that would not pass.
        role.update_columns(removed_at: Time.current, updated_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
        Audit.record("euro_role_removed", actor: by, subject: role, role: role.role, country: role.country,
                                          user_id: role.user_id)
        Notify.create_for([role.user_id], kind: "euro_role_removed", subject: role) if tell
      end
    end
  end
end
