# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# With SIGFACTORY_CLOSED_WORLD=1, a parameter of a public method takes the
# union of what every call passes, where no text that a library or Ruby holds
# spells the method's name. The classes here are invented; the shop boots
# with them. Each method's name says why its parameter has a type, or has none.
class PublicCallersTest < Minitest::Test
  PACKER = <<~RUBY
    class CratePacker
      def packed_by_one_caller(size) = size

      def packed_by_two_callers(size) = size

      def packed_with_a_default(size = 1, label: "none") = [size, label]

      def packed_with_a_made_default(size = rand) = size

      def packed_through_an_unknown_value(size) = size

      def packed_as_an_unknown_value_is(size) = size

      def packed_unlike_an_unknown_value(size) = size

      def packed_with_an_untyped_value(size) = size

      def packed_by_a_name(size) = size

      def packed_by_a_task(size) = size

      def packed_by_a_view(size) = size

      def packed_by_nobody(size) = size

      def packed_and_overridden(size) = size

      def self.packed_on_the_class(size) = size

      def deliver(size) = size

      def coerce(size) = size

      def [](size) = size
    end
  RUBY
  SMALL = <<~RUBY
    class SmallCratePacker < CratePacker
      def packed_and_overridden(size) = super
    end
  RUBY
  # A channel runs its public methods by the names that a browser sends.
  CHANNEL = <<~RUBY
    class CrateChannel < ActionCable::Channel::Base
      def packed_in_a_browser(size) = size

      def packed_here = packed_in_a_browser(1)
    end
  RUBY
  CALLER = <<~RUBY
    class CrateCaller
      def self.run(any)
        packer = CratePacker.new
        packer.packed_by_one_caller(1)
        packer.packed_by_two_callers(1)
        packer.packed_by_two_callers("large")
        packer.packed_with_a_default
        packer.packed_with_a_default("large")
        packer.packed_with_a_made_default
        any.packed_through_an_unknown_value(:small)
        packer.packed_as_an_unknown_value_is(1)
        any.packed_as_an_unknown_value_is(2)
        packer.packed_unlike_an_unknown_value(1)
        any.packed_unlike_an_unknown_value(:small)
        any.packed_through_an_unknown_value
        packer.packed_with_an_untyped_value(any)
        packer.packed_by_a_name(1)
        packer.public_send(:packed_by_a_name, "large")
        packer.packed_by_a_task(1)
        packer.packed_by_a_view(1)
        packer.packed_and_overridden(1)
        CratePacker.packed_on_the_class(1)
        packer.deliver(1)
        packer.coerce(1)
        packer[1]
      end
    end
  RUBY
  TASK = "task(:pack_crates) { CratePacker.new.packed_by_a_task(\"large\") }\n"
  VIEW = "<%= CratePacker.new.packed_by_a_view(\"large\") %>\n"

  def test_a_public_parameter_takes_what_every_caller_passes
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      { "app/models/crate_packer.rb" => PACKER, "app/models/small_crate_packer.rb" => SMALL, "app/channels/crate_channel.rb" => CHANNEL,
        "app/models/crate_caller.rb" => CALLER, "lib/tasks/crates.rake" => TASK, "app/views/crates/_packed.html.erb" => VIEW }.each { |path, text| Probe.write(dir, path, text) }
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      assert_equal ["untyped"], given(dir).values.uniq, "off without the switch"

      ENV["SIGFACTORY_CLOSED_WORLD"] = "1"
      assert_equal({ "packed_by_one_caller" => "::Integer",
                     "packed_by_two_callers" => "::Integer | ::String",
                     "packed_with_a_default" => "::Integer | ::String",
                     "packed_through_an_unknown_value" => "::Symbol",
                     "packed_as_an_unknown_value_is" => "::Integer",
                     "self.packed_on_the_class" => "::Integer" },
                   given(dir).reject { |_, type| type == "untyped" })
    ensure
      ENV.delete("SIGFACTORY_CLOSED_WORLD")
    end
  end

  # The type of the first parameter of each method that the packers write.
  def given(dir)
    status, _out, err = Shop.sigfactory(dir, "rbs")
    assert_equal 0, status, err
    %w[crate_packer small_crate_packer crate_channel].flat_map do |name|
      File.read(File.join(dir, "sig/sigfactory/#{name}.rbs")).scan(/def ((?:self\.)?[\w\[\]]+): \(\??(.*?) size[,)]/)
    end.to_h
  end
end
