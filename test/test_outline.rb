# test/test_outline.rb
# Helpers::Outline: which outlines create_extrusion draws and which it refuses.
require "minitest/autorun"

require_relative "../mcp_for_sketchup/mcp_for_sketchup/core/errors"
require_relative "../mcp_for_sketchup/mcp_for_sketchup/helpers/outline"

class TestOutline < Minitest::Test
  L = MCPforSketchUp::Helpers::Outline
  E = MCPforSketchUp::Core::StructuredError

  ELL = [[0, 0], [300, 0], [300, 100], [100, 100], [100, 200], [0, 200]].freeze
  HOLE = [[20, 20], [60, 20], [60, 60], [20, 60]].freeze

  def refused(points, holes = [])
    assert_raises(E) { L.validate!(points, holes) }.message
  end

  def test_an_l_outline_with_a_hole_passes_in_either_winding
    assert_equal 40_000, L.area(ELL)
    L.validate!(ELL, [HOLE])
    L.validate!(ELL.reverse, [HOLE.reverse])
  end

  def test_shapes_that_are_not_outlines
    assert_match(/3 to/, refused([[0, 0], [1, 0]]))
    assert_match(/3 to/, refused([[0, 0, 0], [10, 0, 0], [0, 10, 0]]))
    assert_match(/3 to/, refused(nil))
    assert_match(/closer than/, refused([[0, 0], [10, 0], [10, 10], [0, 0]]))
  end

  def test_crossing_folded_and_flat_outlines
    assert_match(/crosses or touches/, refused([[0, 0], [10, 10], [10, 0], [0, 10]]))
    assert_match(/crosses or touches/, refused([[0, 0], [10, 0], [5, 0], [5, 5]]))
    assert_match(/crosses or touches|no area/, refused([[0, 0], [10, 0], [20, 0]]))
  end

  def test_holes_must_be_inside_and_apart
    assert_match(/strictly inside/, refused(ELL, [[[400, 400], [410, 400], [410, 410]]]))
    assert_match(/strictly inside/, refused(ELL, [[[0, 20], [60, 20], [60, 60]]]))
    # In the notch of the L: inside its bounding box, outside the outline.
    assert_match(/strictly inside/, refused(ELL, [[[150, 150], [160, 150], [160, 160]]]))
    assert_match(/must not touch/, refused(ELL, [HOLE, [[40, 40], [80, 40], [80, 80]]]))
    assert_match(/must not touch/, refused(ELL, [HOLE, [[30, 30], [40, 30], [40, 40]]]))
  end
end
