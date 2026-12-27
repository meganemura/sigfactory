# frozen_string_literal: true

# Only a live application writer can identify its argument with its
# result. These checks make no claim about a later read of the field.
require "test_helper"
require "sigfactory/reflect"
require "hegel"

class AttributeWriterTest < Minitest::Test
  include Hegel::Syntax::Methods


  def test_replacing_the_body_withdraws_the_fact
    Hegel.test(test_cases: 20, seed: 1522) do |tc|
      field = tc.draw(sampled_from(%i[parcel note item]))
      mode = tc.draw(sampled_from(%i[attr_writer attr_accessor]))
      visibility = tc.draw(sampled_from(%i[private protected public]))
      klass = Class.new
      klass.send(mode, field)
      name = :"#{field}="
      klass.send(visibility, name)
      fetch = -> { read(rows(klass).find { _1[:name] == name.to_s }) }
      assert fetch.call.attribute_writer
      klass.define_method(name) { |_value| nil }
      refute fetch.call.attribute_writer
    end
  end

  def test_boot_distinguishes_an_override_from_an_independent_writer
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      File.open(File.join(dir, "app/models/order.rb"), "a") do |file|
        file.puts <<~RUBY_APP

          class Order
            attr_writer :parcel, :tracking
          end

          class TrackedOrder < Order
            def tracking=(value)
              nil
            end
          end
        RUBY_APP
      end
      File.write(File.join(dir, "app/models/parcel_box.rb"), <<~APP)
        class ParcelBox
          def parcel=(value)
            false
          end
        end
      APP
      results = [false, true].map do |infer|
        File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = #{infer}\n")
        status, out, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, [out, err].join
        text = File.read(File.join(dir, "sig/sigfactory/order.rbs"))
        other = File.read(File.join(dir, "sig/sigfactory/parcel_box.rbs"))
        refute_includes other, "def parcel=: [Value]"
        assert_includes text, "def tracking=: (untyped)"
        text
      end
      assert_includes results.first, "def parcel=: (untyped)"
      assert_includes results.last, "def parcel=: [Value] (Value) ?{ (?) -> untyped } -> Value"
    end
  end

  # Another caller has the signature alone, so the writer must refuse what
  # the variable and the reader leave out, or they must leave out nothing.
  def test_a_writer_agrees_with_its_variable
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      { "shelf" => "class Shelf\n  attr_accessor :amount\n  def initialize = @amount = 1\nend\n",
        "has_height" => "module HasHeight\n  attr_writer :height\nend\n",
        "tall" => "class Tall\n  include HasHeight\n  def initialize = @height = 1\nend\n",
        "base_box" => "class BaseBox\n  attr_writer :width\nend\n",
        "sub_box" => "class SubBox < BaseBox\n  attr_reader :width\n  def initialize = @width = 1\nend\n" }.each do |name, text|
        File.write(File.join(dir, "app/models/#{name}.rb"), text)
      end
      File.write(File.join(dir, "config/sigfactory.rb"), "Sigfactory.infer_types = true\n")
      status, out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, [out, err].join
      written = ->(name) { File.read(File.join(dir, "sig/sigfactory/#{name}.rbs")) }

      assert_includes written["shelf"], "def amount=: (::Integer) ?{ (?) -> untyped } -> ::Integer"
      assert_includes written["shelf"], "def amount: () ?{ (?) -> untyped } -> ::Integer"
      assert_includes written["has_height"], "def height=: [Value] (Value) ?{ (?) -> untyped } -> Value"
      refute_includes written["tall"], "@height"
      assert_includes written["base_box"], "def width=: [Value] (Value) ?{ (?) -> untyped } -> Value"
      assert_includes written["sub_box"], "def width: () ?{ (?) -> untyped } -> untyped"
    end
  end

  def rows(klass)
    reader = Sigfactory::Reflect::Namespaces.allocate
    reader.instance_variable_set(:@real, {})
    reader.instance_variable_set(:@files, Set[File.realpath(__FILE__)])
    reader.send(:defined_methods, [klass])
  end

  def read(row)
    Sigfactory::Facts::Reader.new(JSON.parse(JSON.generate(row)), "method").defined_method
  end

  def test_conflicting_implementations_with_the_same_shape
    writer = read(rows(Class.new { attr_writer :parcel }).first)
    other = writer.with(attribute_writer: false)
    owner = Shop.facts.namespace("Order").with(defined_methods: [writer])
    conflict = owner.with(defined_methods: [other])
    [owner, conflict].permutation.each do |parts|
      refute Sigfactory::Signatures.combine(parts).defined_methods.first.attribute_writer
    end

    assert_raises(Sigfactory::Facts::Invalid) { read(writer.to_json_value.merge(attribute_writer: "yes")) }
  end

  def test_only_rubys_attribute_writer_gets_the_input_back
    klass = Class.new do
      attr_accessor :parcel
      alias other= parcel=
      attr_writer :replaced
      def replaced=(value)
        nil
      end
      def pair=((a, b))
        a
      end
      define_method(:wrapped=) { |v| nil }
      class << self
        attr_writer :item
      end
    end
    found = rows(klass)
    assert_equal ["parcel="], found.select { _1[:attribute_writer] }.map { _1[:name] }
    refute rows(Struct.new(:item)).any? { _1[:attribute_writer] }
    object = klass.new
    assert_nil object.public_send(:parcel=, nil)
    [false, 0, Object.new].each do |value|
      assert_same value, object.public_send(:parcel=, value)
    end
    writer = read(found.find { _1[:name] == "parcel=" })
    assert_equal writer, read(writer.to_json_value)

    old = read(writer.to_json_value.except(:attribute_writer))
    refute old.to_json_value.key?(:attribute_writer)

  end

  # The text says which writers Ruby makes where nothing runs: a gem read
  # in plain mode, or a test class the app never loads.
  def test_the_outline_of_a_text_marks_rubys_writers
    Hegel.test(test_cases: 30, seed: 1527) do |tc|
      field = tc.draw(sampled_from(%w[parcel note item]))
      mode = tc.draw(sampled_from(%w[attr_writer attr_accessor]))
      after = tc.draw(sampled_from([nil, "def #{field}=(value); end", "alias copy= #{field}=", "define_method(:other) { }",
                                    "[1].each { def #{field}=(v); end }", "private :#{field}="]))
      text = "class Box\n  #{mode} :#{field}\n  #{after}\nend\n"
      methods = Sigfactory::Outline.of(text).first.defined_methods
      flagged = methods.select(&:attribute_writer).map(&:name).sort
      expected = case after
                 when /\Adef /, /define_method/, /each/ then []
                 when /\Aalias/ then ["copy=", "#{field}="]
                 else ["#{field}="]
                 end
      assert_equal expected, flagged, text
      refute(methods.any? { _1.attribute_writer && (_1.singleton || !_1.name.end_with?("=")) })
    end
    singleton = Sigfactory::Outline.of("class Box\n  class << self\n    attr_writer :item\n  end\nend\n").first
    refute(singleton.defined_methods.any?(&:attribute_writer))
  end

  # A gem's callers are outside its texts, and one may write
  # `box.parcel = {}`, which the checker reports once the parameter has a type.
  def test_a_plain_project_keeps_rubys_writer_untyped
    Dir.mktmpdir do |dir|
      root = File.realpath(dir)
      { "crate.gemspec" => "Gem::Specification.new do |spec|\n  spec.name = \"crate\"\n  spec.version = \"0.1.0\"\n  spec.summary = \"An invented gem\"\n  spec.authors = [\"Nobody\"]\n  spec.files = Dir[\"lib/**/*.rb\"]\nend\n",
        "lib/crate.rb" => "class Crate\n  attr_accessor :parcel\n  def size = 1\nend\n",
        "config/sigfactory.rb" => "Sigfactory.infer_types = true\n",
        "Steepfile" => "target :lib do\n  signature \"sig\"\n  check \"lib\"\nend\n" }.each do |path, text|
        FileUtils.mkdir_p(File.dirname(File.join(root, path)))
        File.write(File.join(root, path), text)
      end
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, [out, err].join
      written = Dir[File.join(root, "sig/sigfactory/**/*.rbs")].map { File.read(_1) }.join("\n")

      assert_includes written, "def parcel=: (untyped) ?{ (?) -> untyped } -> untyped"
      assert_includes written, "def size: () ?{ (?) -> untyped } -> ::Integer"
    end
  end
end
