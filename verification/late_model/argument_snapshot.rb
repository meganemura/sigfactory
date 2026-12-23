# SIGFACTORY_INTERFACES=0 and 1 in separate processes.
require "test_helper"

class ArgumentSnapshot < Minitest::Test
  def test_argument_before_block
    source = <<~SRC
      class Snapshot
        def title = :ok
        def pos(item, &blk) = item.title
        def kw(item:, &blk) = item.title
        def extra(item, other) = item.title
      end
    SRC
    source = source.delete_suffix("end\n")
    routes = {pos: "pos(saved, &(saved = %s))", kw: "kw(item: saved, &(saved = %s))",
              extra: "extra(saved, (saved = %s))"}
    calls = {}
    routes.each do |name, expr|
      {safe: ["self", "x"], unsafe: ["x", ":title"], plain: ["x", "x"]}.each do |kind, (before, after)|
        label = "#{name}_#{kind}"
        call = format(expr, after)
        call = call.sub(", &(saved = x)", "").sub("(saved = x)", "x") if kind == :plain
        source << "  def #{label}(x)\n    saved = #{before}\n    #{call}\n  end\n"
        calls[source.lines.size + 1] = label
        source << "  def run_#{label} = #{label}(nil)\n"
      end
    end
    source << "end\n"
    scope = Module.new
    scope.module_eval(source)
    obj = scope.const_get(:Snapshot).new
    calls.each_value do |label|
      if label.end_with?("_safe")
        assert_equal :ok, obj.public_send("run_#{label}")
      else
        error = assert_raises(NoMethodError) { obj.public_send("run_#{label}") }
        assert_equal :title, error.name
        assert_nil error.receiver
      end
    end
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.open(File.join(root, "config/sigfactory.rb"), "a") { _1.puts "\nSigfactory.infer_types = true" }
      path = "app/models/snapshot.rb"
      Probe.write(root, path, source)
      code, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, out + err
      text = File.read(File.join(root, "sig/sigfactory/snapshot.rbs"))
      puts text.lines.grep(/def (pos|kw|extra)_/)
      code, msg, err = Shop.sigfactory(root, "check", "--no-baseline", path)
      assert_includes [0, 1], code, err
      puts msg
      lines = msg.scan(/snapshot\.rb:(\d+):/).flatten.map(&:to_i).uniq
      warned = lines.filter_map { calls[_1] }
      p warned
      assert_empty warned.grep(/_safe$/)
      refute_match(/def \w+_safe: .*_Needs_title/, text)
    end
  end
end
