# frozen_string_literal: true

module Euro
  module Roles
    # The account a role is given to: an organizer picked from the form's list of names (a role needs an organizer
    # account, and those are public), or the full e-mail address or handle typed (with or without the @).
    class FindAccount
      def self.call(text, id: nil)
        return EventOrganizer.offered.find_by(id: id)&.user if id.present?

        text = text.to_s.strip.downcase
        return if text.empty?
        return User.find_by(handle: text.delete_prefix("@")) if text.start_with?("@") || text.exclude?("@")

        User.find_by(email_address: text)
      end
    end
  end
end
