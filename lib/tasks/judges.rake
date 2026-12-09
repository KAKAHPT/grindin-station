# frozen_string_literal: true

namespace :grindin do
  desc "List judges who also play the event they judge (run before switching the judges module on); deletes nothing"
  task judge_overlaps: :environment do
    rows = EventStaff.judges.joins(:event, :user)
      .joins("JOIN players ON players.user_id = event_staff.user_id")
      .joins("JOIN event_participants ON event_participants.player_id = players.id " \
             "AND event_participants.event_id = event_staff.event_id")
      .distinct.pluck("events.name", "events.id", "users.name", "users.email_address")
    rows.each { |event, id, name, email| puts "#{event} (#{id}) · #{name} #{email}" }
    puts "#{rows.size} overlaps"
  end
end
