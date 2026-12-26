# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# A line that a person or an agent writes under sig/ for one method of a
# module says nothing of the module's other methods: their self is still what
# the booted app shows, and what they call on it keeps its type.
class HandWrittenModuleShopTest < Minitest::Test
  CONCERN = <<~RUBY
    module Stamped
      extend ActiveSupport::Concern

      def stamped? = persisted?

      def stamp_code = STAMPS.fetch(id)

      def stamp_shown = stamp_code.strip
    end
  RUBY
  MODEL = <<~RUBY
    class StampedCustomer < Customer
      include Stamped
    end
  RUBY
  WRITTEN = <<~RBS
    module Stamped
      def stamp_code: () -> ::String
    end
  RBS

  def test_a_line_for_one_method_of_a_module_takes_no_type_from_the_others
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      { "app/models/concerns/stamped.rb" => CONCERN, "app/models/stamped_customer.rb" => MODEL }.each { |path, text| Probe.write(dir, path, text) }
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      before = given(dir)
      assert_equal "bool", before.fetch("stamped?")
      assert_equal "untyped", before.fetch("stamp_shown")

      Probe.write(dir, "sig/stamps.rbs", WRITTEN)
      # What the file declares is its own to say.
      assert_equal before.except("stamp_code").merge("stamp_shown" => "::String"), given(dir)
    end
  end

  private

  def given(dir)
    status, _out, err = Shop.sigfactory(dir, "rbs")
    assert_equal 0, status, err
    File.read(File.join(dir, "sig/sigfactory/stamped.rbs"))[/^module.*?^end/m].to_s.scan(/def ([\w?]+): .*-> (.+)$/).to_h
  end
end
