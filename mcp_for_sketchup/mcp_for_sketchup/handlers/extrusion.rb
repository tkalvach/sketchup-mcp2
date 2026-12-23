# mcp_for_sketchup/mcp_for_sketchup/handlers/extrusion.rb
module MCPforSketchUp
  module Handlers
    # create_extrusion: a solid from a flat outline with optional holes,
    # pushed up along +Z.
    module Extrusion
      V = MCPforSketchUp::Helpers::Validation
      E = MCPforSketchUp::Helpers::Entities
      U = MCPforSketchUp::Helpers::Units
      O = MCPforSketchUp::Helpers::Operation
      F = MCPforSketchUp::Helpers::Frames
      L = MCPforSketchUp::Helpers::Outline
      ERR = MCPforSketchUp::Core::StructuredError

      def self.create_extrusion(params)
        outer, holes = L.validate!(params["points"], params.fetch("holes", []))
        height = V.require_positive(params, "height")
        if height < L::MIN_EDGE_MM
          raise ERR.new(-32602, "field height must be >= #{L::MIN_EDGE_MM} mm, got #{height}")
        end
        base_z = V.optional_number(params, "base_z")
        name   = V.optional_string(params, "name")
        layer_name = V.optional_string(params, "layer")

        model = E.active_model!
        F.require_open_path_unshared!(model)
        layer = layer_name && model.layers[layer_name]
        if layer_name && layer.nil?
          raise ERR.new(-32602, "layer '#{layer_name}' does not exist; make it with create_layer")
        end

        O.run(model, "Create Extrusion") do
          group = model.active_entities.add_group
          face = draw(group.entities, outer, holes, U.mm_to_inch(base_z))
          face.pushpull((face.normal.z >= 0 ? 1 : -1) * U.mm_to_inch(height))
          unless group.manifold?
            raise ERR.new(-32603, "SketchUp did not make a solid from this outline; nothing was changed")
          end
          group.name = name if name
          group.layer = layer if layer
          MCPforSketchUp::Handlers::Geometry.describe_entity(group).merge("solid" => true)
        end
      end

      # The face bounded by the outline, with the holes cut out of it.
      def self.draw(entities, outer, holes, z)
        points = ->(loop) { loop.map { |x, y| [U.mm_to_inch(x), U.mm_to_inch(y), z] } }
        face = entities.add_face(points.call(outer))
        # A face drawn inside another splits it; erasing it leaves the hole.
        holes.each { |hole| entities.add_face(points.call(hole)).erase! }
        unless face && face.valid? && face.loops.size == holes.size + 1
          raise ERR.new(-32603, "SketchUp did not draw the outline as one face with " \
                                "#{holes.size} holes; nothing was changed")
        end
        face
      end
    end
  end
end
