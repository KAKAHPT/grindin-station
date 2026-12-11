# frozen_string_literal: true

module Euro
  module Roles
    # The account a role is given to: its full e-mail address or its handle (with or without the @). Never a
    # search by name, so the form cannot be used to look people up.
    class FindAccount
      def self.call(text)
        text = text.to_s.strip.downcase
        return if text.empty?
        return User.find_by(handle: text.delete_prefix("@")) if text.start_with?("@") || text.exclude?("@")

        User.find_by(email_address: text)
      end
    end
  end
end
