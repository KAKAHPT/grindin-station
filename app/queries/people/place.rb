# frozen_string_literal: true

module People
  # Where a person is being picked: who may look people up there, which accounts are offered, and what is said of those
  # already in it. A private profile is never offered.
  class Place
    def self.for(kind, id, viewer)
      place = { "staff" => StaffPlace, "team" => TeamPlace }[kind]
      place&.at(id, viewer)
    end

    def initialize(viewer)
      @viewer = viewer
    end

    def users
      User.where(anonymized_at: nil, blocked_at: nil).where.not(visibility: "private").where.not(id: @viewer.id)
    end
  end
end
