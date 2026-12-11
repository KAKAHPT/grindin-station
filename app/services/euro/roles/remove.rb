# frozen_string_literal: true

module Euro
  module Roles
    # Takes a role away; the row stays for the history. A country TO with regional TOs is refused
    # (:has_regionals): they are removed or moved first.
    class Remove
      def self.call(by:, role:)
        return :has_regionals if role.regionals.active.exists?

        role.update!(removed_at: Time.current)
        Audit.record("euro_role_removed", actor: by, subject: role, role: role.role, country: role.country,
                                          user_id: role.user_id)
        Notify.create_for([role.user_id], kind: "euro_role_removed", subject: role)
        true
      end
    end
  end
end
