# frozen_string_literal: true

# What an organizer does from their Community page (Organizers::Community): invite people who played their tournaments
# to an event and write to them. Each person can say no to both (users.organizer_messages).
module Community
  # Players chosen at once.
  MOST = 500
  # The limits of a day are counted over the last 24 hours.
  DAY = 24.hours

  extend self

  # The accounts behind these ids, of players of this organizer's community only; anything else sent is ignored.
  def accounts(organizer, player_ids)
    raise Refused, :too_many if player_ids.size > MOST

    asked = player_ids.to_set(&:to_s)
    ids = Organizers::Community.new(organizer).members.select do |member|
      asked.include?(member.player_id)
    end.map(&:user_id)
    User.where(id: ids).order(:name, :id).to_a
  end

  # Takes messages and invitations from the organizers of tournaments they played, and can sign in to read them.
  def takes?(user) = user.organizer_messages? && !user.blocked? && !user.anonymized?

  # Only the organizer's own person, while the account is active.
  def check!(organizer, person)
    raise Refused, :not_yours if organizer.suspended? || organizer.user_id != person.id
  end

  # One at a time for each organizer, whatever the device: the day's limits and who has what already are read under the
  # lock.
  def in_turn(organizer, person)
    organizer.with_lock(Round::STEP_LOCK) do
      check!(organizer, person)
      yield
    end
  end
end
