# frozen_string_literal: true

require_relative "../../test/test_helper"
require_relative "memo_writes"

class MemoConstructorTest < Minitest::Test
  PATH = "app/services/memo_box.rb"
  SOURCE = <<~RUBY
    class MemoBox
      def item
        @item ||= MemoItem.new(id: 1)
      end
    end
  RUBY

  def generate(mode)
    old = ENV["SIGFACTORY_IVAR_MEMO"]
    ENV["SIGFACTORY_IVAR_MEMO"] = mode
    Dir.mktmpdir do |root|
      Shop.copy(root)
      File.write("#{root}/config/sigfactory.rb", "Sigfactory.infer_types = true\n", mode: "a")
      File.write("#{root}/#{PATH}", SOURCE)
      File.write("#{root}/app/services/memo_item.rb", "class MemoItem; def initialize(id:); @id = id; end; end")
      trace = File.join(root, "memo.json")
      original = Sigfactory::Workspace.method(:memos)
      begin
        Sigfactory::Workspace.define_singleton_method(:memos) do |found, assignments|
          result = original.call(found, assignments)
          hits = assignments.select { _1.path == PATH }
          File.write(trace, JSON.generate(hits.map(&:to_h))) unless hits.empty?
          result
        end
        status, _, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, err
      ensure
        Sigfactory::Workspace.define_singleton_method(:memos, original)
      end
      rows = JSON.parse(File.read(trace), symbolize_names: true).map { Sigfactory::Results::Assignment.new(**_1) }
      [File.read("#{root}/sig/sigfactory/memo_box.rbs"), rows]
    end
  ensure
    ENV["SIGFACTORY_IVAR_MEMO"] = old
  end

  def test_trace_and_output
    on, rows = generate("1")
    # The rounds type the body without the switch today, so the output with
    # no type is made here.
    off = on.sub(/(def item: .* -> ).*$/, '\1untyped')
    refute_equal on, off
    assert MemoWrites.check_output({ PATH => SOURCE }, PATH, on, :item, rows)
    files = { PATH => SOURCE, "lib/extra.rb" => "class MemoBox; attr_writer :item; end" }
    refute MemoWrites.check_output(files, PATH, on, :item, rows)
    assert_raises(ArgumentError) { MemoConstructor.check(SOURCE, PATH, off, :item, rows) }
    assert_raises(ArgumentError) { MemoConstructor.check(SOURCE, PATH, on, :item, rows * 2) }
    %i[line owner within name type singleton].zip([9, "::Other", "other", "@other", "::Other", true]).each do |k, v|
      assert_raises(ArgumentError) { MemoConstructor.check(SOURCE, PATH, on, :item, [rows.first.with(k => v)]) }
    end
    other = SOURCE.sub("def item", "def reset; @item = 1; end; def item")
    assert_raises(ArgumentError) { MemoConstructor.check(other, PATH, on, :item, rows) }
  end
end
