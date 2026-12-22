# mcp_for_sketchup/mcp_for_sketchup/handlers/components.rb
module MCPforSketchUp
  module Handlers
    # make_component and copy_component: a part that repeats is one
    # definition placed several times, so editing it changes every copy.
    module Components
      V = MCPforSketchUp::Helpers::Validation
      E = MCPforSketchUp::Helpers::Entities
      U = MCPforSketchUp::Helpers::Units
      O = MCPforSketchUp::Helpers::Operation
      F = MCPforSketchUp::Helpers::Frames
      ERR = MCPforSketchUp::Core::StructuredError

      MAX_COPIES = 200

      def self.make_component(params)
        id = V.require_id(params)
        name = V.optional_string(params, "name")
        model = E.active_model!
        O.run(model, "Make Component") do
          group = E.find!(id)
          unless group.is_a?(Sketchup::Group)
            raise ERR.new(-32602, "entity #{id} must be a group (a component already is one)")
          end
          F.require_unshared!(group, "entity #{id}")
          identity = E.identity_of(group)
          instance = group.to_component
          E.restore_identity!(instance, identity)
          instance.definition.name = name if name
          describe(instance)
        end
      end

      def self.copy_component(params)
        id = V.require_id(params)
        placements = placements!(params)
        model = E.active_model!
        O.run(model, "Copy Component") do
          source = E.find!(id)
          unless source.is_a?(Sketchup::ComponentInstance)
            raise ERR.new(-32602, "entity #{id} must be a component instance; " \
                                  "turn a group into one with make_component")
          end
          parent = F.require_unshared!(source, "entity #{id}").matrix
          origin = box!(source, parent, id)[0]
          copies = placements.map { |placement| place(source, parent, origin, placement, id) }
          { "definition" => source.definition.name, "copies" => copies }
        end
      end

      # [[:step or :at, [x, y, z] in inches, rotation in degrees]] from either
      # count + step or placements.
      def self.placements!(params)
        list = params.key?("placements")
        row = params.key?("count") || params.key?("step")
        if list == row
          raise ERR.new(-32602, "give either count and step, or placements")
        end
        inches = ->(mm) { mm.map { |v| U.mm_to_inch(v) } }
        if row
          count = V.optional_int_range(params, "count", min: 1, max: MAX_COPIES, default: nil)
          raise ERR.new(-32602, "missing required field: count") if count.nil?
          step = V.require_coords3(params, "step")
          raise ERR.new(-32602, "field step must not be all zeros") if step.all?(&:zero?)
          return (1..count).map { |i| [:step, inches.call(step.map { |v| v * i }), 0] }
        end
        items = params["placements"]
        unless items.is_a?(Array) && items.size.between?(1, MAX_COPIES) && items.all?(Hash)
          raise ERR.new(-32602, "field placements must be 1 to #{MAX_COPIES} objects")
        end
        items.map do |item|
          unknown = item.keys - %w[position rotation_z]
          raise ERR.new(-32602, "unknown placement field '#{unknown[0]}'") unless unknown.empty?
          [:at, inches.call(V.require_coords3(item, "position")),
           V.optional_number(item, "rotation_z")]
        end
      end

      # A new instance beside `source`. :step moves it by the offset; :at puts
      # the min corner of its world box there, after turning it about Z.
      def self.place(source, parent, origin, (kind, vector, angle), id)
        copy = source.parent.entities.add_instance(source.definition, source.transformation)
        copy.name = source.name
        copy.layer = source.layer
        copy.material = source.material
        geometry = MCPforSketchUp::Handlers::Geometry
        unless angle == 0
          geometry.apply_rotation(copy, [0, 0, angle], parent, F.center(box!(copy, parent, id)))
        end
        delta = kind == :step ? vector : geometry.position_delta(box!(copy, parent, id)[0], vector)
        copy.transform!(F.transformation(F.conjugate(F.translation(*delta), parent)))
        geometry.describe_entity(copy)
      end

      def self.box!(entity, parent, id)
        F.entity_box(entity, parent) ||
          raise(ERR.new(-32602, "entity #{id} has no geometry"))
      end

      def self.describe(instance)
        MCPforSketchUp::Handlers::Geometry.describe_entity(instance)
          .merge("definition" => instance.definition.name)
      end
    end
  end
end
