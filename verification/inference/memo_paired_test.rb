# frozen_string_literal: true

require "minitest/autorun"
require "tmpdir"
require_relative "memo_paired"
require_relative "memo_evidence"

class MemoPairedTest < Minitest::Test
  def test_paired_text_run
    Dir.mktmpdir do |root|
      app = File.join(root, "app")
      Dir.mkdir(app)
      File.write(File.join(app, "item.rb"), "class Item; def initialize(id:); @id = id; end; end")
      File.write(File.join(app, "box.rb"), <<~RUBY)
        class Box
          def value
            @value ||= Item.new(id: 1)
          end
        end
      RUBY
      off, on = [0, 1].map do |mode|
        out = File.join(root, mode.to_s)
        MemoPaired.generate(root, out, mode)
        out
      end
      report = MemoCompare.compare(off, on)
      assert_equal 1, report[:gained]
      assert_equal 0, report[:lost]
      assert_equal({ conditional: 1 }, MemoEvidence.compare(off, on))
      assert_raises(RuntimeError) { MemoCompare.compare(on, off) }
      File.write(File.join(on, "lib/app/box.rb"), "# drift\n", mode: "a")
      assert_raises(RuntimeError) { MemoCompare.compare(off, on) }
    end
  end
end
