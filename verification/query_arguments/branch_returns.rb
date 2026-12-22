# frozen_string_literal: true
require "test_helper"
require "open3"
require "json"
require "rbs/test"
class BranchReturns < Minitest::Test
  def test_helpers
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      FileUtils.rm_f(File.join(root, ".sigfactory/facts.json"))
      path = "app/models/order.rb"
      File.open(File.join(root, "config/sigfactory.rb"), "a") { |io| io.puts "\nSigfactory.infer_types = true" }
      cases = {
        sibling: ["if gift_wrap", "  self.coupon_id = nil", "else", "  return 0 unless coupon_id", "end"],
        reverse: ["unless gift_wrap", "  return 0 unless coupon_id", "else", "  self.coupon_id = nil", "end"],
        early: ["if gift_wrap", "  self.coupon_id = nil", "  return 0", "end"],
        recheck: ["self.coupon_id = nil if gift_wrap", "return 0 unless coupon_id"],
        stale: ["self.coupon_id = nil if gift_wrap"]
      }
      file = File.join(root, path)
      methods = cases.keys.product(%i[value fallback])
      File.open(file, "a") do |io|
        io.puts "class Order"
        methods.each do |name, kind|
          io.puts "  def probe_#{name}_#{kind}", "    return 0 unless coupon_id"
          cases.fetch(name).each { |expr| io.puts "    #{expr}" }
          io.puts(kind == :value ? "    coupon_id" : "    coupon_id || 'gone'")
          io.puts "  end"
        end
        io.puts "end"
      end
      script = <<~SRC
        require "./config/environment"
        values = #{methods.inspect}.map { |name, kind|
          [true, false].map { |flag|
            Order.new(coupon_id: 1, gift_wrap: flag).public_send("probe_" + name.to_s + "_" + kind.to_s)
          }
        }
        puts JSON.generate(values)
      SRC
      out, err, ok = Bundler.with_unbundled_env { Open3.capture3(RbConfig.ruby, "-e", script, chdir: root) }
      assert ok.success?, err
      changed = [[nil, 1], ["gone", 1]]
      observations = JSON.parse(out.lines.last)
      assert_equal changed * 2 + [[0, 1]] * 4 + changed, observations
      status, msg, log = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, msg + log
      # These fixtures return only JSON primitives. Check both observations
      # against the generated return type, keeping untyped separate.
      env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
      checker = RBS::Test::TypeCheck.new(self_class: Object, builder: RBS::DefinitionBuilder.new(env: env), sample_size: 100, unchecked_classes: [])
      declarations = RBS::Parser.parse_signature(File.read(File.join(root, "sig/sigfactory/order.rbs"))).last
      order = declarations.select { |d| d.respond_to?(:name) && d.name.to_s == "::Order" }
      members = order.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition)
      mismatches = []
      methods.zip(observations).each do |(name, kind), values|
        key = :"probe_#{name}_#{kind}"
        definitions = members.select { |m| m.kind == :instance && m.name == key }
        assert_equal 1, definitions.size, key.to_s
        overloads = definitions.first.overloads
        assert_equal 1, overloads.size, key.to_s
        type = overloads.first.method_type.type.return_type
        if type.is_a?(RBS::Types::Bases::Any)
          puts "#{key} untyped"
          next
        end
        [true, false].zip(values).each do |flag, value|
          mismatches << [key, flag, value, type.to_s] unless checker.value(value, type)
        end
        puts "#{key} #{type}"
      end
      assert_empty mismatches
    end
  end
end
