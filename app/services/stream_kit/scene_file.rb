# frozen_string_literal: true

module StreamKit
  # The scene collection an organizer imports in OBS (Scene Collection → Import): every scene of StreamKit::Scenes with
  # its cameras in place and one shared page of ours over them. The page has OBS's "Advanced access" to change scenes;
  # importing keeps it (checked in OBS 33). It carries the kit's read-only link, so the file is the organizer's own.
  class SceneFile
    CAMERAS = { "mac" => "macos-avcapture", "windows" => "dshow_input" }.freeze
    MICROPHONES = { "mac" => "coreaudio_input_capture", "windows" => "wasapi_input_capture" }.freeze
    SYSTEMS = CAMERAS.keys.freeze
    NAME = "Grindin Station"
    OVERLAY = "Grindin Station"
    SOUND = "Remote casters"
    # What OBS writes for version 30.0.0, so an older or a newer one opens it.
    VERSION = 503_316_480
    # obs-browser: the page may change scenes, not start or stop the stream (that is 5).
    ADVANCED_ACCESS = 4
    FIT = 2
    FILL = 3
    MIXERS = 255

    def initialize(kit, system:, live_url:, caster_url:)
      @kit = kit
      @camera = CAMERAS.fetch(system)
      @microphone = MICROPHONES.fetch(system)
      @live_url = live_url
      @caster_url = caster_url
    end

    def to_json(*) = JSON.pretty_generate(to_h)

    def to_h
      scenes = Scenes::ALL.map { |scene| scene_source(scene) }
      { name: NAME, groups: [], scene_order: scenes.map { |scene| { name: scene[:name] } },
        current_scene: "Starting", current_program_scene: "Starting", current_transition: "Fade",
        transition_duration: 300, transitions: [], quick_transitions: [], saved_projectors: [], modules: {},
        AuxAudioDevice1: microphone,
        sources: [*cameras.values, *remotes.values, overlay, sound, *scenes], version: 2 }
    end

    private

    # Each camera is one source, chosen once and used in every scene.
    def cameras
      @cameras ||= Scenes::ALL.flat_map { |scene| scene.cameras.keys }.uniq.index_with { |name| source(name, @camera, {}) }
    end

    # OBS keeps the microphone in the collection, not in its settings: without this an imported one has no voice.
    def microphone = source("Mic/Aux", @microphone, { device_id: "default" })

    def overlay
      @overlay ||= browser(OVERLAY, @live_url, Scenes::WIDTH, Scenes::HEIGHT, webpage_control_level: ADVANCED_ACCESS)
    end

    # A caster at home, over the same caster's camera: empty until the dock says the caster is remote.
    def remotes
      @remotes ||=
        (1..Scenes::CASTERS.size).to_h do |number|
          ["Caster #{number}",
           browser("Caster #{number} at home", @caster_url.call(number), 960, 540, reroute_audio: true)]
        end
    end

    # Under every scene, so casters at home are heard whatever is on stream; off the picture, so they are not seen.
    def sound
      @sound ||= source(SOUND, "scene", scene_items(remotes.values.map do |remote|
        item(remote, [0, 1200, 960, 540], FIT)
      end),
                        mixers: 0)
    end

    def scene_source(scene)
      boxes =
        scene.cameras.flat_map do |name, box|
          [cameras.fetch(name), remotes[name]].compact.map { |camera| item(camera, box, FILL) }
        end
      items = [item(sound, Scenes::FULL, FIT), *boxes, item(overlay, Scenes::FULL, FIT)]
      source(scene.name, "scene", scene_items(items),
             mixers: 0)
    end

    def scene_items(items)
      { id_counter: items.size, custom_size: false, items: items.each.with_index(1).map do |item, id|
        item.merge(id: id)
      end }
    end

    def browser(name, url, width, height, **settings)
      source(name, "browser_source", { url: url, width: width, height: height, css: "", shutdown: false,
                                       restart_when_active: false, reroute_audio: false, **settings })
    end

    def source(name, kind, settings, mixers: MIXERS)
      { prev_ver: VERSION, name: name, uuid: uuid(name), id: kind, versioned_id: kind, settings: settings,
        mixers: mixers, sync: 0, flags: 0, volume: 1.0, balance: 0.5, enabled: true, muted: false, hotkeys: {},
        private_settings: {} }
    end

    # The same kit always gives the same file.
    def uuid(name) = Digest::UUID.uuid_v5(Digest::UUID::URL_NAMESPACE, "#{@kit.id}/#{name}")

    def item(source, (left, top, width, height), bounds)
      { name: source[:name], source_uuid: source[:uuid], visible: true, locked: true, rot: 0.0, align: 5,
        bounds_type: bounds, bounds_align: 0, bounds_crop: bounds == FILL, pos: { x: left.to_f, y: top.to_f },
        bounds: { x: width.to_f, y: height.to_f }, scale: { x: 1.0, y: 1.0 }, scale_filter: "disable",
        blend_method: "default", blend_type: "normal", private_settings: {} }
    end
  end
end
