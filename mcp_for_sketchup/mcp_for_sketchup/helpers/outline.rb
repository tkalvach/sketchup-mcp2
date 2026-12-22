# mcp_for_sketchup/mcp_for_sketchup/helpers/outline.rb
module MCPforSketchUp
  module Helpers
    # Checks of the 2D outlines create_extrusion draws from, in mm. Pure math:
    # SketchUp draws a crossing or touching outline without complaint and the
    # result is not the solid the caller meant, so it is refused up front.
    module Outline
      MIN_EDGE_MM = 0.1
      MAX_POINTS  = 500
      MAX_HOLES   = 50
      EPS         = 1e-6 # mm

      class << self
        # The outline and the holes, or -32602 naming what is wrong.
        def validate!(points, holes)
          outer = loop!(points, "points")
          refuse("field holes must be an array of outlines") unless holes.is_a?(Array)
          refuse("at most #{MAX_HOLES} holes") if holes.size > MAX_HOLES
          inner = holes.each_with_index.map { |h, i| loop!(h, "holes[#{i}]") }
          inner.each_with_index do |hole, i|
            unless hole.all? { |p| inside?(p, outer) } && !loops_touch?(hole, outer)
              refuse("holes[#{i}] must lie strictly inside points, without touching it")
            end
            inner.first(i).each_with_index do |other, j|
              if loops_touch?(hole, other) || inside?(hole[0], other) || inside?(other[0], hole)
                refuse("holes[#{i}] must not touch, overlap or contain holes[#{j}]")
              end
            end
          end
          [outer, inner]
        end

        def area(loop)
          loop.each_index.sum do |i|
            a, b = loop[i - 1], loop[i]
            a[0] * b[1] - b[0] * a[1]
          end.abs / 2.0
        end

        private

        def loop!(value, name)
          unless value.is_a?(Array) && value.size.between?(3, MAX_POINTS) &&
                 value.all? { |p| p.is_a?(Array) && p.size == 2 && p.all? { |c| c.is_a?(Numeric) } }
            refuse("field #{name} must be 3 to #{MAX_POINTS} points [x, y] in mm")
          end
          value.each_index do |i|
            next if Math.hypot(value[i][0] - value[i - 1][0], value[i][1] - value[i - 1][1]) >= MIN_EDGE_MM
            refuse("field #{name} has two neighbouring points closer than #{MIN_EDGE_MM} mm " \
                   "(do not repeat the first point at the end)")
          end
          refuse("field #{name} crosses or touches itself") if self_touching?(value)
          refuse("field #{name} encloses no area") unless area(value) > EPS
          value
        end

        def edges(loop)
          loop.each_index.map { |i| [loop[i - 1], loop[i]] }
        end

        def self_touching?(loop)
          list = edges(loop)
          n = list.size
          (0...n).any? do |i|
            (i + 1...n).any? do |j|
              a, b = list[i]
              c, d = list[j]
              if j == i + 1 || (i.zero? && j == n - 1)
                # Neighbours share a corner; they may not fold back on each other.
                shared, p, q = j == i + 1 ? [b, a, d] : [a, b, c]
                on_segment?(p, shared, q) || on_segment?(q, shared, p)
              else
                segments_touch?(a, b, c, d)
              end
            end
          end
        end

        def loops_touch?(one, two)
          edges(one).any? { |a, b| edges(two).any? { |c, d| segments_touch?(a, b, c, d) } }
        end

        def side(a, b, p)
          cross = (b[0] - a[0]) * (p[1] - a[1]) - (b[1] - a[1]) * (p[0] - a[0])
          length = Math.hypot(b[0] - a[0], b[1] - a[1])
          return 0 if (cross / length).abs <= EPS
          cross.positive? ? 1 : -1
        end

        def on_segment?(p, a, b)
          side(a, b, p).zero? &&
            p[0].between?([a[0], b[0]].min - EPS, [a[0], b[0]].max + EPS) &&
            p[1].between?([a[1], b[1]].min - EPS, [a[1], b[1]].max + EPS)
        end

        def segments_touch?(a, b, c, d)
          return true if on_segment?(c, a, b) || on_segment?(d, a, b) ||
                         on_segment?(a, c, d) || on_segment?(b, c, d)
          side(a, b, c) * side(a, b, d) < 0 && side(c, d, a) * side(c, d, b) < 0
        end

        # Even-odd rule; callers reject points on the boundary with loops_touch?.
        def inside?(p, loop)
          edges(loop).count do |a, b|
            (a[1] > p[1]) != (b[1] > p[1]) &&
              p[0] < a[0] + (p[1] - a[1]) * (b[0] - a[0]) / (b[1] - a[1]).to_f
          end.odd?
        end

        def refuse(message)
          raise MCPforSketchUp::Core::StructuredError.new(-32602, message)
        end
      end
    end
  end
end
