# mcp_for_sketchup/mcp_for_sketchup/handlers/organize.rb
module MCPforSketchUp
  module Handlers
    # update_entities, group_entities and explode_group: names, layers (tags)
    # and grouping of parts already in the model.
    module Organize
      V = MCPforSketchUp::Helpers::Validation
      E = MCPforSketchUp::Helpers::Entities
      O = MCPforSketchUp::Helpers::Operation
      F = MCPforSketchUp::Helpers::Frames
      ERR = MCPforSketchUp::Core::StructuredError

      MAX_IDS = 500

      def self.update_entities(params)
        ids = ids!(params)
        name = V.optional_string(params, "name")
        layer_name = V.optional_string(params, "layer")
        unless name || layer_name
          raise ERR.new(-32602, "give name, layer or both")
        end
        model = E.active_model!
        layer = layer!(model, layer_name)
        O.run(model, "Update Entities") do
          entities = parts!(ids)
          entities.each do |entity|
            entity.name = name if name
            entity.layer = layer if layer
          end
          { "entities" => entities.map { |entity| describe(entity) } }
        end
      end

      def self.group_entities(params)
        ids = ids!(params)
        name = V.optional_string(params, "name")
        layer_name = V.optional_string(params, "layer")
        model = E.active_model!
        layer = layer!(model, layer_name)
        F.require_open_path_unshared!(model)
        O.run(model, "Group Entities") do
          entities = parts!(ids)
          # SketchUp can crash when add_group takes entities from outside the
          # context that is open for editing.
          here = model.active_entities.to_a
          outside = entities.reject { |entity| here.include?(entity) }
          unless outside.empty?
            raise ERR.new(-32602, "entity #{outside[0].entityID} is not at the level open for " \
                                  "editing (top level of the model unless a group is open)")
          end
          group = model.active_entities.add_group(entities)
          group.name = name if name
          group.layer = layer if layer
          describe(group)
        end
      end

      def self.explode_group(params)
        id = V.require_id(params)
        model = E.active_model!
        O.run(model, "Explode Group") do
          group = E.find!(id)
          unless group.is_a?(Sketchup::Group)
            raise ERR.new(-32602, "entity #{id} must be a group; components are not exploded")
          end
          F.require_unshared!(group, "entity #{id}")
          released = group.explode
          raise ERR.new(-32603, "SketchUp could not explode entity #{id}") unless released
          parts = released.select do |item|
            item.is_a?(Sketchup::Group) || item.is_a?(Sketchup::ComponentInstance)
          end
          { "ok" => true, "entities" => parts.map { |entity| describe(entity) } }
        end
      end

      def self.ids!(params)
        ids = params["ids"]
        unless ids.is_a?(Array) && ids.size.between?(1, MAX_IDS)
          raise ERR.new(-32602, "field ids must be 1 to #{MAX_IDS} entity IDs")
        end
        ids.map { |id| V.require_id({ "ids" => id }, "ids") }.uniq
      end

      def self.parts!(ids)
        ids.map do |id|
          entity = E.find!(id)
          E.require_group_or_component!(entity, "entity #{id}")
          F.require_unshared!(entity, "entity #{id}")
          entity
        end
      end

      def self.layer!(model, name)
        return nil unless name
        model.layers[name] ||
          raise(ERR.new(-32602, "layer '#{name}' does not exist; make it with create_layer"))
      end

      def self.describe(entity)
        MCPforSketchUp::Handlers::Geometry.describe_entity(entity)
          .merge("layer" => entity.layer.name)
      end
    end
  end
end
