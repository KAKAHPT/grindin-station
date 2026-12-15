# frozen_string_literal: true

module Discord
  # Fills in a /me answer: the player's place, score and record as text (the numbers of the league page) and their
  # card as a picture under it. Without the picture (drawing failed) the text goes alone.
  class MeCardJob < ApplicationJob
    FILE = "me.png"

    queue_as :default
    self.enqueue_after_transaction_commit = true
    self.log_arguments = false # the arguments hold Discord's interaction token
    retry_on Discord::RateLimited, Discord::Unavailable, attempts: 3, wait: 2.seconds

    def perform(participant_id, token, locale)
      participant = EventParticipant.find_by(id: participant_id) or return

      I18n.with_locale(locale) do
        message = { embeds: [{ title: participant.name, description: text(participant), color: Reply::GOLD }],
                    allowed_mentions: { parse: [] } }
        message, files = with_picture(message, participant)
        Client.new.edit_interaction(token, message, files: files)
      end
    end

    private

    def text(participant) # rubocop:disable Metrics/AbcSize -- the four figures of the league page
      order = participant.event.standings_order
      row = order.find { |ranked| ranked.id == participant.id } || participant
      place = order.index(row)&.+(1)
      rate = row.win_rate
      [I18n.t("discord.me.place", rank: place ? I18n.t("leagues.me.rank", rank: place) : "–", players: order.size,
                                  score: ActiveSupport::NumberHelper.number_to_delimited(row.league_score.to_i)),
       I18n.t("leagues.me.record", wins: row.number_of_wins, losses: row.number_of_losses,
                                   draws: row.number_of_draws),
       I18n.t("discord.me.games", games: row.league_games, rate: rate ? "#{(rate * 100).round}%" : "–")].join("\n")
    end

    def with_picture(message, participant)
      png = Pictures::Player.png(participant)
      message[:embeds][0][:image] = { url: "attachment://#{FILE}" }
      [message.merge(attachments: [{ id: 0, filename: FILE }]), [{ name: FILE, data: png }]]
    rescue LoadError, Vips::Error => e
      Rails.logger.warn("Discord /me picture not drawn (#{e.class.name})")
      [message, []]
    end
  end
end
