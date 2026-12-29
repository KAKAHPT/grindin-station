# frozen_string_literal: true

# The player block of the new look (shared/_who) and the preload its pictures need.
module WhoHelper
  AVATAR = { avatar_attachment: { blob: { variant_records: { image_attachment: :blob } } } }.freeze
  # A participant's player and account with the picture, for preload(seatings: { event_participant: WHO }).
  WHO = { player: { user: AVATAR } }.freeze

  # Loads the pictures (and their small variant) of these participants' accounts in a few queries.
  def preload_who(participants)
    users = participants.filter_map { |participant| participant.player&.user }.uniq
    ActiveRecord::Associations::Preloader.new(records: users, associations: AVATAR).call if users.any?
    participants
  end

  # The team beside the name, on the player's own word (User#team_beside_name).
  def who_team(user) = (user.team_beside_name.presence if user && Features.on?(:teams))

  # The commander shown on a public page: only when the organizer shows commanders.
  def public_commander(event, participant)
    commander_text(participant) if event.show_commanders_in_standings
  end
end
