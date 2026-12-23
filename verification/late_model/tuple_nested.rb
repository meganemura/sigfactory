require "test_helper"

class TupleNested < Minitest::Test
  def test_nested
    routes = {
      array: "holder.fetch(0)",
      hash: "table.fetch(:pair)",
      array_dup: "holder.dup.fetch(0)",
      hash_dup: "table.dup.fetch(:pair)",
      values: "table.values.fetch(0)",
      literal: "[pair].fetch(0)",
      hash_literal: "{pair: pair}.fetch(:pair)",
      read_only: "[pair].fetch(0)",
      copy_only: "[pair.dup].fetch(0)",
      separate: "holder.fetch(0).dup"
    }
    unchanged = %i[separate read_only copy_only]
    source = +"class Sample\n"
    routes.each do |name, route|
      start = if %i[literal hash_literal read_only copy_only].include?(name)
                ""
              elsif route.start_with?("table")
                "table = {pair: pair}"
              else
                "holder = [pair]"
              end
      source << <<~SRC
        def #{name}
          pair = 7.divmod(2)
          #{start}
          #{route}#{".public_send(:fill, :changed)" unless name == :read_only}
          pair[0]
        end
      SRC
    end
    source << "end\n"
    scope = Module.new
    scope.module_eval(source)
    obj = scope.const_get(:Sample).new
    routes.each_key do |name|
      assert_equal(unchanged.include?(name) ? 3 : :changed, obj.public_send(name))
    end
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
      assert_equal routes.keys.map(&:to_s).sort, results.keys.sort
      unchanged.each { |name| assert_includes %w[untyped ::Integer], results.fetch(name.to_s) }
      assert_empty results.reject { |k, t| unchanged.include?(k.to_sym) || t == "untyped" || t.include?("::Symbol") }
    end
  end
end
