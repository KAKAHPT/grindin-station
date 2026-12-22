# frozen_string_literal: true

require "test_helper"

# Every Discord sign-in or link keeps the Discord username current (player names, owner 2026-12-22).
module Accounts
  class ConnectIdentityDiscordNameTest < ActiveSupport::TestCase
    def discord_auth(verified:)
      OmniAuth::AuthHash.new(provider: "discord", uid: "d-1", info: { email: "player1@example.com", name: "p1" },
                             extra: { raw_info: { email: "player1@example.com", verified: verified } })
    end

    test "entrar de novo com o Discord atualiza o nome do Discord guardado" do
      user = users(:player_two)
      identity = user.identities.create!(provider: "discord", uid: "d-1", name: "old_name")

      ConnectIdentity.call(auth: discord_auth(verified: true))
      assert_equal "p1", identity.reload.name
      assert_not_nil identity.name_checked_at
    end

    test "um nome em branco do Discord não apaga o guardado" do
      user = users(:player_two)
      identity = user.identities.create!(provider: "discord", uid: "d-1", name: "kept")
      blank = OmniAuth::AuthHash.new(provider: "discord", uid: "d-1", info: { email: "player1@example.com", name: "" },
                                     extra: { raw_info: { verified: true } })

      ConnectIdentity.call(auth: blank)
      assert_equal "kept", identity.reload.name
    end
  end
end
