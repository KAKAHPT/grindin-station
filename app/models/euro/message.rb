# frozen_string_literal: true

module Euro
  # One line of a request's thread: who did what, in which role, and the note they left (required on send back,
  # decline and asking for more tickets). Only the request's chain and site admins read it.
  class Message < ApplicationRecord
    BODY = (10..1000)

    belongs_to :subject, polymorphic: true
    belongs_to :author, class_name: "User", optional: true

    validates :kind, :role_kind, presence: true
    validates :body, length: { maximum: BODY.max }

    # The note as it may be stored: trimmed, nil when empty. Refused when a reason is required and too short, and
    # whenever it is too long.
    def self.note!(text, required:)
      note = text.to_s.strip
      raise Refused, :reason_required if required && note.length < BODY.min
      raise Refused, :reason_too_long if note.length > BODY.max

      note.presence
    end

    def self.write!(subject:, by:, kind:, body:)
      role = by.role
      create!(subject: subject, author: by.user, kind: kind, body: body, role_kind: role&.role || "site_admin",
              role_place: (if role
                             role.regional_to? ? role.region.presence || role.country : role.country
                           end))
    end

    # "Country TO · Spain", in the reader's language.
    def role_label
      place =
        if role_place.to_s.match?(/\A[A-Z]{2}\z/)
          I18n.t("profiles.countries.#{role_place}",
                 default: role_place)
        else
          role_place
        end
      [I18n.t("euro.roles.#{role_kind}", default: role_kind.humanize), place.presence].compact.join(" · ")
    end
  end
end
