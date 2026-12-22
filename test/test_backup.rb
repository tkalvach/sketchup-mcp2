# test/test_backup.rb
# Core::Backup: a copy before the first change, a new one after the interval,
# no change without a copy. Dispatch asks for it for every tool that writes.
require "minitest/autorun"
require "tmpdir"

require_relative "../mcp_for_sketchup/mcp_for_sketchup/core/errors"
require_relative "../mcp_for_sketchup/mcp_for_sketchup/core/backup"
require_relative "../mcp_for_sketchup/mcp_for_sketchup/handlers/dispatch"

class TestBackup < Minitest::Test
  B = MCPforSketchUp::Core::Backup
  E = MCPforSketchUp::Core::StructuredError
  D = MCPforSketchUp::Handlers::Dispatch

  class FakeModel
    attr_reader :path, :copies

    def initialize(path, ok: true)
      @path = path
      @ok = ok
      @copies = []
    end

    def save_copy(target)
      return false unless @ok
      File.write(target, "skp")
      @copies << target
      true
    end
  end

  def setup
    B.reset!
    @dir = Dir.mktmpdir
    @model = FakeModel.new(File.join(@dir, "table [1].skp"))
    @t0 = Time.new(2026, 1, 2, 3, 4, 5)
  end

  def teardown
    FileUtils.remove_entry(@dir)
    B.reset!
  end

  def test_first_change_writes_a_copy_next_to_the_model
    copy = B.guard!(@model, @t0)
    assert_equal File.join(@dir, "table [1]_mcp_backups", "table [1]_20260102_030405.skp"), copy
    assert File.exist?(copy)
  end

  def test_one_copy_per_interval
    B.guard!(@model, @t0)
    B.guard!(@model, @t0 + B::INTERVAL_S - 1)
    assert_equal 1, @model.copies.size
    B.guard!(@model, @t0 + B::INTERVAL_S)
    assert_equal 2, @model.copies.size
  end

  def test_a_deleted_copy_or_a_reset_makes_a_new_one
    File.delete(B.guard!(@model, @t0))
    B.guard!(@model, @t0 + 1)
    B.reset!
    B.guard!(@model, @t0 + 2)
    assert_equal 3, @model.copies.size
  end

  def test_only_the_newest_copies_stay_and_other_files_are_left
    dir = File.join(@dir, "table [1]_mcp_backups")
    FileUtils.mkdir_p(dir)
    File.write(File.join(dir, "keep me.skp"), "user's")
    (B::KEEP + 3).times { |i| B.guard!(@model, @t0 + i * B::INTERVAL_S) }
    names = Dir.children(dir)
    assert_includes names, "keep me.skp"
    assert_equal B::KEEP + 1, names.size
    refute_includes names, File.basename(@model.copies.first)
  end

  def test_unsaved_model_is_refused
    error = assert_raises(E) { B.guard!(FakeModel.new(""), @t0) }
    assert_match(/never been saved/, error.message)
  end

  def test_failed_copy_is_refused_and_tried_again
    model = FakeModel.new(File.join(@dir, "a.skp"), ok: false)
    2.times { assert_raises(E) { B.guard!(model, @t0) } }
  end

  def test_reading_tools_need_no_backup
    (D::READ_ONLY_TOOLS + %w[export export_scene]).each do |tool|
      refute D.needs_backup?(tool), tool
    end
  end

  def test_writing_tools_need_a_backup
    writing = D::ALLOWED_ARGS.keys - D::READ_ONLY_TOOLS - %w[export export_scene eval_ruby]
    writing.each { |tool| assert D.needs_backup?(tool), tool }
    refute D.needs_backup?("no_such_tool")
  end
end
