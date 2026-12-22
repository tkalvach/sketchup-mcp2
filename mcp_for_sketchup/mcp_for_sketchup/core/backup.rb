# mcp_for_sketchup/mcp_for_sketchup/core/backup.rb
require "fileutils"

module MCPforSketchUp
  module Core
    # A copy of the model is written before an MCP client first changes it, and
    # again once the last copy is older than INTERVAL_S. The copies go to
    # "<model name>_mcp_backups" next to the model; only the newest KEEP stay.
    # No copy, no change: every failure here refuses the tool call.
    module Backup
      INTERVAL_S = 30 * 60
      KEEP       = 10

      UNSAVED_MESSAGE =
        "the model has never been saved, so no backup copy can be made and nothing " \
        "was changed. Ask the user to save the model in SketchUp (File → Save), " \
        "then try again."

      @last = {} # model path => [Time of the copy, path of the copy]

      class << self
        # Forget the copies made so far: the next change makes a new one.
        # Called when the server starts.
        def reset!
          @last = {}
        end

        def guard!(model, now = Time.now)
          path = model.path.to_s
          refuse(UNSAVED_MESSAGE) if path.empty?

          made_at, copy = @last[path]
          return copy if made_at && now - made_at < INTERVAL_S && File.exist?(copy)

          copy = write_copy(model, path, now)
          @last[path] = [now, copy]
          prune(File.dirname(copy), stem(path))
          copy
        end

        private

        def stem(path)
          File.basename(path, File.extname(path))
        end

        def write_copy(model, path, now)
          dir  = File.join(File.dirname(path), "#{stem(path)}_mcp_backups")
          copy = File.join(dir, "#{stem(path)}_#{now.strftime('%Y%m%d_%H%M%S')}.skp")
          FileUtils.mkdir_p(dir)
          unless model.save_copy(copy) && File.exist?(copy)
            refuse("could not write the backup copy #{copy}, so nothing was changed")
          end
          Logger.log_tool("backup", "saved", copy) if defined?(Logger.log_tool)
          copy
        rescue StructuredError
          raise
        rescue StandardError => e
          refuse("could not write a backup copy (#{e.class}: #{e.message}), so nothing was changed")
        end

        # Removes only files this module could have named, oldest first. A copy
        # that cannot be removed (locked by a sync client) is left for later.
        def prune(dir, name)
          pattern = /\A#{Regexp.escape(name)}_\d{8}_\d{6}\.skp\z/
          copies = Dir.children(dir).grep(pattern).sort
          copies.first([copies.size - KEEP, 0].max).each do |old|
            begin
              File.delete(File.join(dir, old))
            rescue SystemCallError => e
              Logger.log("WARN", "backup: could not remove #{old}: #{e.message}")
            end
          end
        end

        def refuse(message)
          raise StructuredError.new(-32000, message)
        end
      end
    end
  end
end
