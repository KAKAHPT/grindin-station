# frozen_string_literal: true

# Another approved organizer account, for the collaborating organizations tests (2026-12-21).
module Collaborators
  def other_organizer(name: "Loja Dragão")
    suffix = SecureRandom.hex(3)
    user = User.create!(name: "Pessoa #{suffix}", email_address: "org-#{suffix}@example.com", password: "password123",
                        handle: "org#{suffix}")
    EventOrganizer.create!(user: user, name: "#{name} #{suffix}")
  end
end
