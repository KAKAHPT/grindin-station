# frozen_string_literal: true

module Community
  # Writes to players of an organizer's community: one notice each under the bell, no e-mail. Left out: who takes no
  # messages, and who had two from this organizer in the last 24 hours. The same words again reach only who does not
  # have them, so two clicks tell everybody once.
  class SendMessage
    List = Data.define(:to_tell, :not_taking, :over_limit, :told)
    # not_taking and over_limit: how many were left out for each reason.
    Sent = Data.define(:message, :recipients, :not_taking, :over_limit)

    KIND = "community_message"
    SENDS_A_DAY = 20
    PER_PLAYER = 2

    class << self
      def call(organizer:, by:, body:, player_ids:) = new(organizer, by, body).call(player_ids)

      # What the window says before writing. body: once there are words, to leave out who has them.
      def preview(organizer:, by:, player_ids:, body: nil)
        Community.check!(organizer, by)
        accounts = Community.accounts(organizer, player_ids)
        had = messages_of_the_day(organizer, accounts)
        groups = accounts.group_by { |user| group(user, had.fetch(user.id, []), body) }
        List.new(**List.members.index_with { |name| groups.fetch(name, []) })
      end

      private

      def group(user, bodies, body)
        return :not_taking unless Community.takes?(user)
        return :told if body && bodies.include?(body)

        bodies.size < PER_PLAYER ? :to_tell : :over_limit
      end

      # { user id => the texts they got from this organizer in the last 24 hours }
      def messages_of_the_day(organizer, accounts)
        texts = organizer.community_messages.where(created_at: DAY.ago..).pluck(:id, :body).to_h
        Notification.where(kind: KIND, subject_type: "CommunityMessage", subject_id: texts.keys, user_id: accounts)
          .pluck(:user_id, :subject_id).group_by(&:first)
          .transform_values { |rows| rows.map { |_user_id, message_id| texts.fetch(message_id) } }
      end
    end

    def initialize(organizer, person, body)
      @organizer = organizer
      @person = person
      @message = CommunityMessage.new(event_organizer: organizer, user: person, body: body)
    end

    def call(player_ids)
      raise Refused, :text unless @message.valid?

      Community.in_turn(@organizer, @person) do
        send_to(self.class.preview(organizer: @organizer, by: @person, player_ids: player_ids, body: @message.body))
      end
    end

    private

    # Who has these words already is told so before the day's limit: a second click is no message more.
    def send_to(list)
      refuse_all(list) if list.to_tell.empty?

      check_day!
      tell(list.to_tell)
      Sent.new(message: @message, recipients: list.to_tell.size, not_taking: list.not_taking.size,
               over_limit: list.over_limit.size)
    end

    def refuse_all(list)
      raise Refused.new(:told, count: list.told.size) if list.told.any?

      raise Refused.new(:nobody, count: list.not_taking.size + list.over_limit.size)
    end

    def check_day!
      raise Refused, :day_limit if @organizer.community_messages.where(created_at: DAY.ago..).count >= SENDS_A_DAY
    end

    def tell(accounts)
      @message.recipients_count = accounts.size
      @message.save!
      Notify.create_for(accounts.map(&:id), kind: KIND, subject: @message)
      Audit.record("community_message_sent", actor: @person, subject: @organizer, recipients: accounts.size)
    end
  end
end
