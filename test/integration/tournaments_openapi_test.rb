# frozen_string_literal: true

require "test_helper"

# docs/api/tournaments.openapi.yaml is what EDHTop16 reads our tournaments by: what the site answers, and the example in
# the document, are exactly what it says.
class TournamentsOpenapiTest < ActionDispatch::IntegrationTest
  include FinishedTournament

  TYPES = { "object" => Hash, "array" => Array, "string" => String, "integer" => Integer, "null" => NilClass }.freeze

  setup do
    @doc = YAML.safe_load_file(Rails.root.join("docs/api/tournaments.openapi.yaml"))
    @operation = @doc["paths"].fetch("/api/v1/tournaments").fetch("get")
  end

  test "the answer is the document's, and so is its example" do
    t = finished_tournament
    first = t.event_participants.find_by!(final_position: 1)
    first.update_columns(commander: "Kinnan", decklist: "https://moxfield.com/decks/x") # rubocop:disable Rails/SkipsModelValidations
    get "/api/v1/tournaments", headers: { "Authorization" => "Bearer #{ApiKey.create!(name: 'Stats').make!}" }

    assert_equal 1, response.parsed_body["tournaments"].size
    ok = @operation["responses"]["200"]["content"]["application/json"]

    assert_empty wrong(response.parsed_body, ok["schema"])
    assert_empty wrong(ok["example"], ok["schema"])
  end

  test "each refusal is one the document names" do
    get "/api/v1/tournaments"
    refusal = @operation["responses"][response.status.to_s]["content"]["application/json"]

    assert_empty wrong(response.parsed_body, refusal["schema"])
    assert_equal response.parsed_body, refusal["example"]
  end

  test "the check itself sees what is missing, too much or of another kind" do
    schema = { "$ref" => "#/components/schemas/Seat" }

    assert_empty wrong({ "seat" => 1, "player" => "p_#{'a' * 20}" }, schema)
    assert_equal 1, wrong({ "seat" => 1 }, schema).size
    assert_equal 1, wrong({ "seat" => 1, "player" => "ana" }, schema).size
    assert_equal 2, wrong({ "seat" => "1", "player" => "p_#{'a' * 20}", "name" => "Ana" }, schema).size
  end

  private

  # Every place where the value is not what the schema says; only what this document uses of JSON Schema.
  def wrong(value, schema, path = "answer")
    schema = referred(schema)
    return wrong_choice(value, schema["oneOf"], path) if schema["oneOf"]
    return ["#{path}: #{value.inspect}"] unless kind?(value, schema)

    case value
    when Hash then keys_apart(value, schema, path) + wrong_values(value, schema["properties"], path)
    when Array then value.flat_map.with_index { |item, i| wrong(item, schema["items"], "#{path}[#{i}]") }
    else []
    end
  end

  def referred(schema) = schema["$ref"] ? @doc.dig(*schema["$ref"].delete_prefix("#/").split("/")) : schema

  def wrong_choice(value, choices, path)
    choices.one? { |choice| wrong(value, choice).empty? } ? [] : ["#{path}: none of them"]
  end

  def kind?(value, schema)
    Array(schema["type"]).any? { |type| value.is_a?(TYPES.fetch(type)) } &&
      (schema["enum"].nil? || schema["enum"].include?(value)) &&
      (schema["pattern"].nil? || value.match?(Regexp.new(schema["pattern"])))
  end

  def keys_apart(value, schema, path)
    (schema["required"] - value.keys).map { |key| "#{path}: no #{key}" } +
      (value.keys - schema["properties"].keys).map { |key| "#{path}: #{key} is not in the document" }
  end

  def wrong_values(value, known, path)
    value.slice(*known.keys).flat_map { |key, item| wrong(item, known[key], "#{path}.#{key}") }
  end
end
