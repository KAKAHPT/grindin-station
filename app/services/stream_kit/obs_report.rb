# frozen_string_literal: true

module StreamKit
  # What the page in OBS says of itself every little while: it is there, OBS's version, whether it may change scenes
  # and which scene is on. Someone who changes the scene by hand in OBS is right: the stream's state follows it, so the
  # dock shows what is on. A report from before the dock's last order (another seq) changes nothing.
  class ObsReport
    def self.call(...) = new(...).call

    def initialize(kit, params)
      @kit = kit
      @scene = params[:scene].to_s.first(80).presence
      @seq = Integer(params[:seq], exception: false)
      @facts = { "scene" => @scene, "level" => Integer(params[:level], exception: false),
                 "version" => params[:version].to_s.first(20).presence }.compact
    end

    def call
      changed = !@kit.obs_on? || @facts != @kit.obs
      @kit.update_columns(obs: @facts, obs_seen_at: Time.current) # rubocop:disable Rails/SkipsModelValidations
      changed = follow_scene || changed
      @kit.announce if changed
    end

    private

    def follow_scene # rubocop:disable Metrics/AbcSize
      scene = Scenes.named(@scene) or return false

      @kit.with_lock do
        state = Stage.of(@kit)
        next false if @seq != state["seq"] || on?(state, scene) || !@kit.open?

        state["before"] = state["screen"] if scene.screen == "cameras"
        state["screen"] = scene.screen
        state["layout"] = scene.layout if scene.screen == "table"
        @kit.update!(state: state, history: followed(state), version: @kit.version + 1)
      end
    end

    # Undo of a press that had nothing to do with the screen stays on the scene chosen by hand.
    def followed(state)
      last, *older = @kit.history
      return @kit.history if last.nil? || (state["screen"] == "table" && last["table"].nil?)

      [last.merge(state.slice("screen", "layout", "before")), *older]
    end

    def on?(state, scene)
      state["screen"] == scene.screen && (scene.screen != "table" || state["layout"] == scene.layout)
    end
  end
end
