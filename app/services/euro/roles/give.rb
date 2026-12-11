# frozen_string_literal: true

module Euro
  module Roles
    # Gives a person a role in the championship. The organizer account is the person's own; a regional TO sits under
    # the given country TO and takes its country. Refused (RecordInvalid) when the rules of Euro::Role say no, also
    # when someone else gave the same role a moment before (the database's unique index).
    class Give
      # place: country:, region:, parent: (the country TO above a regional TO), each optional.
      def self.call(by:, user:, role:, **place)
        Role.transaction(requires_new: true) do
          given = Role.create!(attributes(by, user, role, place))
          Audit.record("euro_role_given", actor: by, subject: given, role: given.role, country: given.country,
                                          user_id: user.id)
          Notify.create_for([user.id], kind: "euro_role_given", subject: given)
          given
        end
      rescue ActiveRecord::RecordNotUnique
        raise ActiveRecord::RecordInvalid, taken(user, role)
      end

      def self.attributes(by, user, role, place)
        parent = place[:parent]
        { user: user, role: role, country: parent&.country || place[:country], region: place[:region], parent: parent,
          event_organizer: user.event_organizer, added_by: by }
      end

      def self.taken(user, role)
        Role.new(user: user, role: role).tap { |record| record.errors.add(:role, :taken) }
      end
      private_class_method :attributes, :taken
    end
  end
end
