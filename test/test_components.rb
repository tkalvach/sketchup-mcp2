# test/test_components.rb
# Handlers::Components.placements!: the two ways to say where copies go.
require "minitest/autorun"

require_relative "../mcp_for_sketchup/mcp_for_sketchup/core/errors"
require_relative "../mcp_for_sketchup/mcp_for_sketchup/helpers/validation"
require_relative "../mcp_for_sketchup/mcp_for_sketchup/helpers/units"
require_relative "../mcp_for_sketchup/mcp_for_sketchup/helpers/entities"
require_relative "../mcp_for_sketchup/mcp_for_sketchup/helpers/operation"
require_relative "../mcp_for_sketchup/mcp_for_sketchup/helpers/frames"
require_relative "../mcp_for_sketchup/mcp_for_sketchup/handlers/components"

class TestComponents < Minitest::Test
  C = MCPforSketchUp::Handlers::Components
  E = MCPforSketchUp::Core::StructuredError

  def test_a_row_is_count_steps_from_the_source
    kinds, vectors, angles = C.placements!("count" => 3, "step" => [254, 0, 0]).transpose
    assert_equal %i[step step step], kinds
    assert_equal [10.0, 20.0, 30.0], vectors.map { |v| v[0].round(6) }
    assert_equal [0, 0, 0], angles
  end

  def test_placements_carry_position_and_rotation
    kind, vector, angle = C.placements!("placements" => [{ "position" => [25.4, 0, 0], "rotation_z" => 90 }])[0]
    assert_equal [:at, 1.0, 90.0], [kind, vector[0].round(6), angle]
  end

  def test_refused_requests
    [{}, { "count" => 1 }, { "step" => [1, 0, 0] }, { "count" => 0, "step" => [1, 0, 0] },
     { "count" => 2, "step" => [0, 0, 0] }, { "placements" => [] }, { "placements" => [[0, 0, 0]] },
     { "placements" => [{ "position" => [0, 0, 0], "turn" => 1 }] },
     { "count" => 1, "step" => [1, 0, 0], "placements" => [{ "position" => [0, 0, 0] }] }].each do |params|
      assert_raises(E, params.inspect) { C.placements!(params) }
    end
  end
end
