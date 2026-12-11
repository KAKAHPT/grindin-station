# frozen_string_literal: true

module Euro
  module Roles
    # Ends every role of an account that is going away (account deletion). A country TO's regional TOs end with
    # them and are told, since nobody is left above them; the Final TO adds them again under the next country TO.
    # What their finished events still hold is then the Final TO's to give or close (Chain.acts_for?).
    class EndAll
      def self.call(user:)
        Championship.current.with_lock do
          Role.active.where(user: user).find_each do |role|
            role.regionals.active.find_each { |regional| Remove.finish(by: nil, role: regional) }
            Remove.finish(by: nil, role: role, tell: false)
          end
        end
      end
    end
  end
end
