require "test_helper"
class TupleIdentity < Minitest::Test
  def test_aliases
    shared = {
      direct: "pair", array: "Array(pair)", to_a: "pair.to_a", to_ary: "pair.to_ary",
      itself: "pair.itself", tapped: "pair.tap {}", yielded: "pair.then { |v| v }",
      outer: "[pair].dup.first", outer_hash: "{a: pair}.dup.fetch(:a)",
      outer_values: "{a: pair}.values_at(:a).first", parenthesized: "([pair].first)",
      fetched: "[1].fetch(1, pair)", missing: "{other: 1}.fetch(:key) { pair }",
      missing_array: "[1].fetch(1) { pair }", missing_hash: "Hash.new { pair }[:key]",
      empty_fetch: "[].fetch(0) { pair }", empty_key: "{}.fetch(:key) { pair }",
      empty_find: "[].find(-> { pair }) { true }", new_fetch: "Array.new.fetch(0) { pair }",
      new_key: "Hash.new.fetch(:key) { pair }",
      found_block: "[1].find(-> { pair }) { false }"
    }
    detached = {
      empty_copy: "{}.fetch(:key) { pair.dup }", copied: "pair.dup", cloned: "pair.clone", sliced: "pair[0, 2]",
      new_array: "Array.new(pair)", spread: "[*pair]", plus: "pair + []",
      fallback_copy: "{other: 1}.fetch(:key) { pair.dup }", inner: "[pair.dup].first", inner_hash: "{a: pair.dup}.fetch(:a)"
    }
    if ENV["CLEAN"] == "1"
      shared.delete_if { |name, _| name.to_s.start_with?("empty_") }
      detached.delete(:empty_copy)
    end
    if ENV["EXITS"] == "1"
      shared = {
        early_break: "Hash.new.fetch(:key) { break pair if pair; [1] }",
        mid_break: "Hash.new.fetch(:key) { break pair; [1] }",
        via_named: "(fn = ->(_) { pair }; Hash.new.fetch(:key, &fn))",
        nested_break: "Hash.new.fetch(:key) { [1].each { break pair } }",
        via_next: "Hash.new.fetch(:key) { next pair }",
        via_break: "Hash.new.fetch(:key) { break pair }",
        via_if: "Hash.new.fetch(:key) { next pair if pair; pair.dup }",
        via_local: "Hash.new.fetch(:key) { local = pair; local }",
        via_proc: "Hash.new.fetch(:key, &->(_) { pair })"
      }
      detached = { copied: "Hash.new.fetch(:key) { break pair.dup }" }
    end
    routes = shared.merge(detached)
    source = +"class Sample\n"
    routes.each do |name, expr|
      source << <<~SRC
        def #{name}
          pair = 7.divmod(2)
          other = #{expr}
          other.public_send(:fill, :changed)
          pair[0]
        end
      SRC
    end
    source << "  def reader = #{ENV["EXITS"] == "1" ? "via_break" : "new_key"}.odd?\nend\n"
    scope = Module.new
    scope.module_eval(source)
    obj = scope.const_get(:Sample).new
    routes.each_key do |name|
      assert_equal(shared.key?(name) ? :changed : 3, obj.public_send(name))
    end
    error = assert_raises(NoMethodError) { obj.reader }
    assert_equal :changed, error.receiver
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
      results.delete("reader")
      status, msg, err = Shop.sigfactory(root, "check", "--no-baseline", "lib/sample.rb")
      assert_includes [0, 1], status, err
      puts msg, err
      assert_equal routes.keys.map(&:to_s).sort, results.keys.sort
      p lost: detached.keys.select { results.fetch(_1.to_s) == "untyped" }
      assert_empty shared.keys.select { results.fetch(_1.to_s) == "::Integer" }
    end
  end
end
