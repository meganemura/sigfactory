require "test_helper"

class TupleLength < Minitest::Test
  def test_removal
    routes = {
      stable: "", copy: "pair.dup.clear", cleared: "pair.clear",
      popped: "pair.pop", shifted: "pair.shift", deleted: "pair.delete_at(0)",
      sliced: "pair.slice!(0, 1)", rejected: "pair.reject! { true }",
      removed: "pair.delete_if { true }", kept: "pair.keep_if { false }",
      deduplicated: "pair.uniq!", by_value: "pair.delete(1)",
      filter_alias: "pair.filter! { false }", filtered: "pair.select! { false }", aliased: "other = pair; other.pop"
    }
    unchanged = %i[stable copy]
    source = +"class Sample\n"
    routes.each do |name, operation|
      source << <<~SRC
        def #{name}
          pair = #{name == :deduplicated ? 3 : 7}.divmod(2)
          #{operation}
          pair[1]
        end
      SRC
    end
    source << "  def caller_read = popped.succ\nend\n"
    scope = Module.new
    scope.module_eval(source)
    obj = scope.const_get(:Sample).new
    routes.each_key do |name|
      value = obj.public_send(name)
      unchanged.include?(name) ? assert_equal(1, value) : assert_nil(value)
    end
    error = assert_raises(NoMethodError) { obj.caller_read }
    assert_nil error.receiver
    assert_equal :succ, error.name
    Dir.mktmpdir do |root|
      File.write(File.join(root, "sample.gemspec"), "Gem::Specification.new { |s| s.name = 'sample' }")
      Probe.write(root, "lib/sample.rb", source)
      assert_equal 0, Shop.sigfactory(root, "init").first
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n") unless ENV["DEFAULT"]
      code, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, code, out + err
      text = File.read(File.join(root, "sig/sigfactory/sample.rbs"))
      puts text
      results = text.scan(/def (\w+): .* -> (.*)$/).to_h
      results.delete("caller_read")
      status, msg, err = Shop.sigfactory(root, "check", "--no-baseline", "lib/sample.rb")
      assert_includes [0, 1], status, err
      puts msg, err
      assert_equal routes.keys.map(&:to_s).sort, results.keys.sort
      assert_equal "::Integer", results.fetch("stable") unless ENV["DEFAULT"]
      assert_empty results.select { |k, t| !unchanged.include?(k.to_sym) && !%w[untyped nil ::NilClass].include?(t) && !t.end_with?("?") && !t.split(" | ").include?("nil") }
    end
  end
end
