# frozen_string_literal: true

require "test_helper"

# The name that a test gives a stand-in runs no method, so in the booted shop
# a method that its class alone calls still starts with the variable written.
class StubbedNamesTest < Minitest::Test
  # Each class of the shop, with the line of a test that names its method, and
  # whether that line may run the method on an object that wrote nothing.
  LINES = {
    "a_stub" => ["Crate.any_instance.expects(:zpack)", false],
    "a_spy" => ["Crate.any_instance.stubs(:zpack).returns(1)", false],
    "a_word" => ["# zpack is what the \"zpack\" test speaks of", false],
    "a_send" => ["Crate.new.public_send(:zpack)", true],
    "a_name_kept" => ["NAME = :zpack", true],
    "a_call" => ["Crate.new.zpack", true]
  }.freeze

  def crate(name)
    <<~RUBY
      class #{name}
        def run
          @label = "large"
          z#{name.downcase}
        end

        def z#{name.downcase}
          @label.upcase
        end

        def clear
          @label = nil
        end
      end
    RUBY
  end

  def test_a_name_that_a_stub_takes
    names = LINES.keys.to_h { [_1, "Crate#{_1.delete("_").capitalize}"] }
    Dir.mktmpdir do |root|
      Shop.copy(root, database: true)
      File.write(File.join(root, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      names.each do |key, name|
        Probe.write(root, "app/models/#{name.gsub(/(?<=.)[A-Z]/) { "_#{_1}" }.downcase}.rb", crate(name))
        Probe.write(root, "test/models/#{key}_test.rb", "require \"test_helper\"\nclass #{name}Test < ActiveSupport::TestCase\n  test \"it\" do\n    #{name}.new.run\n    #{LINES.fetch(key).first.gsub("Crate", name).gsub("zpack", "z#{name.downcase}").sub(/\ANAME/, "name")}\n  end\nend\n")
      end
      status, out, err = Shop.sigfactory(root, "rbs")
      assert_equal 0, status, out + err
      said = Shop.sigfactory(root, "check", "--no-baseline").first(2).join
      refused = names.select { |_, name| said.match?(%r{^app/models/#{name.gsub(/(?<=.)[A-Z]/) { "_#{_1}" }.downcase}\.rb:8:}) }.keys
      assert_equal LINES.select { |_, (_, runs)| runs }.keys, refused, said
    end
  end
end
