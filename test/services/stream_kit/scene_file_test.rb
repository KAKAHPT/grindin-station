# frozen_string_literal: true

require "test_helper"

module StreamKit
  # The file OBS imports: its shape is OBS's own (checked by importing it in OBS 33).
  class SceneFileTest < ActiveSupport::TestCase
    include StreamKitTestHelper

    CAMERAS = ["Caster 1", "Caster 2", "Caster 3", "Player camera", "Table camera"].freeze

    def file(system)
      SceneFile.new(stream_kit, system: system, live_url: "https://x.test/stream/live#t=key",
                                caster_url: ->(number) { "https://x.test/stream/live/caster#t=key&n=#{number}" }).to_h
    end

    test "every scene has the kit's page on top, its cameras exactly in place and the casters' sound" do
      data = file("windows")
      sources = data[:sources].index_by { |source| source[:uuid] }

      assert_equal Scenes::ALL.map(&:name), data[:scene_order].pluck(:name)
      Scenes::ALL.each do |scene|
        items = data[:sources].find do |source|
          source[:name] == scene.name && source[:id] == "scene"
        end[:settings][:items]

        assert_equal [SceneFile::SOUND, SceneFile::OVERLAY], [items.first[:name], items.last[:name]]
        scene.cameras.each do |name, (left, top, width, height)|
          item = items.find { |one| one[:name] == name }
          assert_equal [left, top, width, height].map(&:to_f), [*item[:pos].values, *item[:bounds].values]
        end
        assert(items.all? { |item| sources.key?(item[:source_uuid]) })
      end
    end

    # OBS keeps the microphone in the collection: an imported one without it has no voice.
    test "the computer's own microphone comes with it, of the system's own kind" do
      { "windows" => "wasapi_input_capture", "mac" => "coreaudio_input_capture" }.each do |system, kind|
        StreamKit::Kit.delete_all
        microphone = file(system)[:AuxAudioDevice1]

        assert_equal ["Mic/Aux", kind, { device_id: "default" }, 255, false],
                     microphone.values_at(:name, :id, :settings, :mixers, :muted)
      end
    end

    test "one camera source each, of the system's own kind, and one page allowed to change scenes" do
      { "windows" => "dshow_input", "mac" => "macos-avcapture" }.each do |system, kind|
        StreamKit::Kit.delete_all
        sources = file(system)[:sources]

        assert_equal CAMERAS, sources.select { |one|
          one[:id] == kind
        }.pluck(:name).sort
        page = sources.find { |one| one[:name] == SceneFile::OVERLAY && one[:id] == "browser_source" }
        assert_equal [4, "https://x.test/stream/live#t=key"], page[:settings].values_at(:webpage_control_level, :url)
      end
    end
  end
end
