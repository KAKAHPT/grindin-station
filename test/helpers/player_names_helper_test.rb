# frozen_string_literal: true

require "test_helper"

class PlayerNamesHelperTest < ActionView::TestCase
  setup do
    @event = TournamentBuilder.build(players: 2, organizer: event_organizers(:standard_organizer),
                                     state: :registration_open)
    @entry = @event.event_participants.order(:created_at).first
    @entry.player.user.update!(name: "Bartholomew Alexander Fitzgerald-Montgomery")
    @entry.player.user.identities.create!(provider: "discord", uid: "9", name: "a_long_handle_of_thirty_two_chr")
  end

  def short(mode)
    @event.update!(player_names: mode)
    Current.reset
    short_player_name(@event.event_participants.includes(player: :user).find(@entry.id))
  end

  test "Name is cut as before" do
    assert_equal truncate("Bartholomew Alexander Fitzgerald-Montgomery"), short("name")
  end

  test "Discord shows the whole username" do
    assert_equal "a_long_handle_of_thirty_two_chr", short("discord")
  end

  test "Name / Discord cuts only the name" do
    assert_equal "Bartholomew Ale... / a_long_handle_of_thirty_two_chr", short("both")
  end
end
