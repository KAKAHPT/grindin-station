# frozen_string_literal: true

require "test_helper"

# Phone notices (Web Push, owner 2026-12-22): the message, who signs it and where it may go.
class PushTest < ActiveSupport::TestCase
  include PushDevices
  include ActiveJob::TestHelper

  delegate :decode, to: :Push

  test "a message is sealed as in the example of RFC 8291, byte for byte" do
    with_push do
      keys = { p256dh: decode(P256DH), auth: decode(AUTH), salt: decode("DGv6ra1nlYgDCS1FRnbzlw"),
               server: Push::Vapid.send(:private_key) }
      sealed = Push::Encryption.call("When I grow up, I want to be a watermelon", **keys)
      assert_equal "DGv6ra1nlYgDCS1FRnbzlwAAEABBBP4z9KsN6nGRTbVYI_c7VJSPQTBtkgcy27mlmlMoZIIgDll6e3vCYLocInmY" \
                   "WAmS6TlzAC8wEqKK6PBru3jl7A_yl95bQpu6cVPTpK4Mqgkf1CXztLVBSt2Ks3oZwbuwXPXLWyouBWLVWGNWQexS" \
                   "gSxsj_Qulcy4a-fN",
                   Push.encode(sealed)
    end
  end

  test "the signed line names the push service, the site and the public key, for under a day" do
    with_push do
      line = Push::Vapid.authorization("https://fcm.googleapis.com")
      token, key = line.match(/\Avapid t=(\S+), k=(\S+)\z/).captures
      assert_equal Push::Vapid.public_key, key
      assert_equal 65, decode(key).bytesize
      claims, header = JWT.decode(token, Push::Vapid.send(:private_key), true, algorithm: "ES256")
      assert_equal "ES256", header["alg"]
      assert_equal "https://fcm.googleapis.com", claims["aud"]
      assert_operator claims["exp"], :<, 1.day.from_now.to_i
      assert_match(%r{\Ahttps://}, claims["sub"])
    end
  end

  test "the feature exists only with a whole key" do
    [nil, "", "abc", Push.encode("\0" * 32)].each do |key|
      with_env("VAPID_PRIVATE_KEY" => key) { assert_not Push.configured?, key.inspect }
    end
    with_push { assert_predicate Push, :configured? }
  end

  test "it writes only to the browsers' push services" do
    good = %w[https://fcm.googleapis.com/fcm/send/x https://web.push.apple.com/x
              https://updates.push.services.mozilla.com/wpush/v2/x https://db5p.notify.windows.com/w/?token=x]
    bad = %w[http://fcm.googleapis.com/x https://fcm.googleapis.com:8443/x https://me@fcm.googleapis.com/x
             https://127.0.0.1/x https://169.254.169.254/x https://fcm.googleapis.com.evil.test/x
             https://evilpush.apple.com/x https://push.apple.com@evil.test/x] + ["", nil, "https://a b"]
    good.each { |url| assert Push.endpoint(url), url }
    bad.each { |url| assert_nil Push.endpoint(url), url.inspect }
  end

  test "a published round asks for one push run with its bell rows; without the key, none" do
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :swiss)
    round = event.rounds.create!(type: SwissRound, number: 1)
    with_push do
      assert_enqueued_jobs(1, only: Notifications::PushJob) { round.update!(published: true) }
      ids = Notification.where(kind: "round_published", subject: round).ids
      assert_equal 4, ids.size
      assert_enqueued_with(job: Notifications::PushJob, args: ->(args) { args.first.sort == ids.sort })
      assert_no_enqueued_jobs(only: Notifications::PushJob) { Notify.create_for([users(:player_one).id], kind: "registered", subject: event) }
    end
    assert_no_enqueued_jobs(only: Notifications::PushJob) { Notify.round(round, kind: "round_published") }
  end

  test "messages of the staff are pushed too" do
    event = TournamentBuilder.build(players: 4, organizer: event_organizers(:standard_organizer), state: :swiss)
    event.event_staff.create!(user: users(:player_one), role: "judge")
    with_push do
      owner = event.event_organizer.user
      assert_enqueued_jobs(1, only: Notifications::PushJob) { EventMessages::Send.call(event: event, sender: owner, body: "Lunch") }
      assert_enqueued_jobs(1, only: Notifications::PushJob) { StaffMessages::Send.call(event: event, sender: owner, body: "Help") }
    end
  end
end
