# frozen_string_literal: true

module Discord
  module Pictures
    # A league game's result as a picture (the owner's pick C): the winner's registered commander art (else the
    # league's cover, else a plain background) with VICTORY, the name, the points won, the new score and place,
    # then the four players with their changes, the league's name and the Grindin mark. A draw says DRAW. Public
    # names only, never an e-mail. In the current locale.
    class Result
      BAND = [976, 340].freeze

      def self.png(pod) = new(pod).png

      def initialize(pod)
        @pod = pod
        @league = pod.league_table.league
      end

      def png = Render.png(svg)

      def svg
        @svg ||= Render.svg("result", **picture)
      end

      private

      def picture
        game = Scoring::PointWager.new(@league).game_for(@pod) || { changes: {}, scores: {} }
        kind, images = pick_background
        { logo: Render.logo, eyebrow: eyebrow, aside: aside, background: kind, images: images,
          winner: winner && Render.fit(winner.name, 28), headline: headline(game), credit: credit(kind),
          players: seated.map { |participant| player(participant, game) } }
      end

      def seated
        @seated ||= @pod.seatings.includes(event_participant: { player: :user })
          .sort_by(&:order).map(&:event_participant)
      end

      def winner
        return @winner if defined?(@winner)

        id = @pod.current_results.find { |result| result.is_a?(Win) }&.event_participant_id
        @winner = id && seated.find { |participant| participant.id == id }
      end

      def eyebrow = "#{Render.fit(@league.name, 40)} · #{I18n.t('discord.pictures.game', number: @pod.round.number)}"

      def aside = I18n.t("leagues.tables.table_of", name: Render.fit(@pod.league_table.opener.name, 20))

      # "+300 · 1,300 · now 1st"
      def headline(game) # rubocop:disable Metrics/AbcSize -- the points won, the new score and the new place
        return unless winner

        place = @league.ranked_participants.index { |participant| participant.id == winner.id }&.+(1)
        [signed(game[:changes][winner.id]), number(game[:scores][winner.id]),
         place && I18n.t("discord.pictures.now", place: place, ordinal: place.ordinalize)].compact.join(" · ")
      end

      def player(participant, game)
        change = game[:changes][participant.id]
        { name: Render.fit(participant.name, 15), change: signed(change), tone: tone(change),
          won: winner&.id == participant.id }
      end

      def tone(change)
        return :none if change.nil? || change.zero?

        change.positive? ? :up : :down
      end

      # [:art | :cover | :plain, [data: addresses]]
      def pick_background
        if commander_art
          urls = commander_art.art_urls.first(2)
          images = urls.filter_map { |url| Render.data_uri(Commanders::ArtFile.bytes(url), *slice(urls.size)) }
          return [:art, images] if images.size == urls.size
        elsif @league.cover.attached?
          cover = Render.data_uri(cover_bytes, *BAND)
          return [:cover, [cover]] if cover
        end
        [:plain, []]
      end

      # One art fills the band; two partners share it half and half.
      def slice(count) = [BAND[0] / count, BAND[1]]

      def commander_art
        return @commander_art if defined?(@commander_art)

        name = winner&.commander_text.presence
        @commander_art = name && CommanderArt.for([name])[name]
      end

      def cover_bytes
        @league.cover.download
      rescue ActiveStorage::FileNotFoundError
        nil
      end

      # "NAJEELA, THE BLADE-BLOSSOM · ART: PETE VENTERS" (Scryfall asks to credit an art crop's artist).
      def credit(kind) = (Render.fit(commander_art.credit, 70).upcase if kind == :art)

      def signed(value)
        return if value.nil?

        value.negative? ? "−#{number(value.abs)}" : "+#{number(value)}"
      end

      def number(value) = value && ActiveSupport::NumberHelper.number_to_delimited(value)
    end
  end
end
