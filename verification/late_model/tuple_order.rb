require "test_helper"

class TupleOrder < Minitest::Test
  def test_order
    routes = {
      stable: "", copy: "pair.dup.reverse!", reversed: "pair.reverse!",
      rotated: "pair.rotate!", sorted: "pair.sort!", by_value: "pair.sort_by! { |v| v }",
      shuffled: "pair.shuffle!(random: Random.new(0))",
      aliased: "other = pair; other.reverse!"
    }
    unchanged = %i[stable copy]
    source = +"class Sample\n"
    routes.each do |name, operation|
      source << <<~SRC
        def #{name}
          pair = 7.5.divmod(2)
          #{operation}
          pair[0]
        end
      SRC
    end
    source << "  def caller_read = reversed.odd?\nend\n"
    scope = Module.new
    scope.module_eval(source)
    obj = scope.const_get(:Sample).new
    routes.each_key do |name|
      value = obj.public_send(name)
      assert_instance_of(unchanged.include?(name) ? Integer : Float, value)
    end
    error = assert_raises(NoMethodError) { obj.caller_read }
    assert_equal 1.5, error.receiver
    assert_equal :odd?, error.name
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
      assert_empty results.select { |k, t| !unchanged.include?(k.to_sym) && t == "::Integer" }
    end
  end
end
