# frozen_string_literal: true

namespace :grindin do
  desc "Link a player account's profile to the organizer account it runs events through: " \
       "rails grindin:organizes_as[player_email,organizer_email] (leave the second out to remove the link)"
  task :organizes_as, %i[player_email organizer_email] => :environment do |_, args|
    find = ->(email) { User.find_by(email_address: email.to_s.strip.downcase) || abort("No user with that e-mail.") }
    player = find.call(args[:player_email])
    if args[:organizer_email].present?
      organizer = find.call(args[:organizer_email]).event_organizer || abort("That account is not an organizer.")
    end
    player.update!(organizes_as: organizer)
    Audit.record(:organizes_as_set, actor: nil, subject: player, organizer: organizer&.name)
    puts organizer ? "#{player.name}'s profile now links to #{organizer.name}." : "#{player.name}: link removed."
  end
end
