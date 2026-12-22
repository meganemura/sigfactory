# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# The signatures give every method an optional block. A refusal of `&block`
# for that `?` alone is the app's only when a call may give no block.
class GivenBlocksTest < Minitest::Test
  LOCK = <<~RUBY
    class Lock
      def hold(&block)
        Mutex.new.synchronize(&block)
      end
    end
  RUBY

  def test_a_refusal_goes_only_where_every_call_gives_a_block
    ["Lock.new.hold { 1 }", "Lock.new.hold(&:x)", "lock.hold { 1 }; other.hold do 2 end", "lock.hold(&method(:x))", "lock.hold(&-> { 1 })"].each { assert explained?(LOCK, _1), _1 }
    ["", "Lock.new.hold", "lock.hold { 1 }; lock.hold", "lock.hold(&blk)", "lock.hold(&nil)", "lock.hold(&find(:x))", "lock.hold { 1 }; lock.send(:hold)",
     "lock.hold { 1 }; run('hold')"].each { refute explained?(LOCK, _1), _1 }
  end

  def test_the_block_handed_on_is_the_defs_own
    assert explained?(LOCK.gsub("&block", "&"), "lock.hold { 1 }")
    ["block = nil if late?\n    Mutex.new.synchronize(&block)", "[nil].each { |block| Mutex.new.synchronize(&block) }", "other = block\n    Mutex.new.synchronize(&other)"].each do |body|
      refute explained?(LOCK.sub("Mutex.new.synchronize(&block)", body), "lock.hold { 1 }"), body
    end
  end

  def test_a_text_the_check_leaves_out_counts
    assert explained?(LOCK, "lock.hold { 1 }", others: { "lib/tasks/a.rake" => "task(:a) { lock.hold { 1 } }", "a.erb" => "<%= holding %>" })
    ["lock.hold", "<% lock.hold %>"].each { refute explained?(LOCK, "lock.hold { 1 }", others: { "lib/tasks/a.rake" => _1 }), _1 }
  end

  def test_a_name_a_signature_declares_and_another_refusal_stay
    refute explained?(LOCK, "lock.hold { 1 }", declared: ["hold"])
    refute explained?(LOCK, "lock.hold { 1 }", message: "Cannot pass a value of type `::Proc` as a block-pass-argument of type `^() -> X(1)`")
  end

  # Runs with the checker the run names, so the words it prints are held too.
  def test_check_leaves_the_refusal_out
    Dir.mktmpdir do |dir|
      gemspec = "Gem::Specification.new { |s| s.name = \"crate\"; s.version = \"0.1.0\"; s.summary = \"An invented gem\"; s.authors = [\"Nobody\"]; s.files = [] }\n"
      open = LOCK.sub("Lock", "Open").sub("hold", "keep")
      { "crate.gemspec" => gemspec, "lib/lock.rb" => LOCK, "lib/open.rb" => open, "lib/use.rb" => "Lock.new.hold { 1 }\nOpen.new.keep\n" }.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(dir, path)))
        File.write(File.join(dir, path), text)
      end
      Shop.sigfactory(dir, "init")
      Shop.sigfactory(dir, "rbs")
      _, out, = Shop.sigfactory(dir, "check", "--json", "--no-baseline")
      assert_equal ["lib/open.rb"], out.lines.map { JSON.parse(_1) }.select { _1["id"] == Sigfactory::GivenBlocks::ID }.map { _1["path"] }
    end
  end

  private

  def explained?(text, use, others: {}, declared: [], message: nil)
    files = { "lock.rb" => text, "use.rb" => use }
    at = text.lines.index { _1.include?("synchronize(&") }
    found = Sigfactory::Diagnostic.new(path: "lock.rb", line: at + 1, column: text.lines.fetch(at).index("(&") + 1, severity: "warning", id: Sigfactory::GivenBlocks::ID,
                                       message: message || "Cannot pass a value of type `(^ -> untyped | nil)` as a block-pass-argument of type `^() -> X(1)`",
                                       model: nil, kind: nil, name: nil, nil_read: nil, suggestion: nil)
    Sigfactory::GivenBlocks.new(files, others, ->(name) { declared.include?(name) }).explains?(found)
  end
end
