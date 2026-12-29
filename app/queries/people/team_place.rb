# frozen_string_literal: true

module People
  # A team: its captain invites. Only public profiles are offered.
  class TeamPlace < Place
    def self.at(id, viewer)
      return unless Features.on?(:teams)

      team = Team.find_by(id: id) if id.present?
      new(team, viewer) if team&.owned_by?(viewer)
    end

    def initialize(team, viewer)
      super(viewer)
      @team = team
    end

    def users = super.where(visibility: "public")

    def notes(users)
      @team.memberships.where(user_id: users.map(&:id)).pluck(:user_id, :status)
        .to_h { |id, status| [id, I18n.t(status == "accepted" ? "people.in_team" : "people.waiting")] }
    end
  end
end
