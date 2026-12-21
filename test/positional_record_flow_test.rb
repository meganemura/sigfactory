# frozen_string_literal: true

require "test_helper"

class PositionalRecordFlowTest < Minitest::Test
  def test_labels_flow_through_a_private_call_and_leave_the_cache
    previous = ENV["SIGFACTORY_POSITIONAL_RECORDS"]
    Dir.mktmpdir do |root|
      Probe.write(root, "parcel.gemspec", 'Gem::Specification.new { |s| s.name = "parcel" }')
      Probe.write(root, "lib/parcel.rb", <<~SOURCE)
        class Parcel
          def run = deliver(label: "book")

          private

          def deliver(fields) = extract(fields)
          def extract(data) = data[:label]
        end
      SOURCE
      status, _, err = Shop.sigfactory(root, "init")
      assert_equal 0, status, err
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
      %w[0 1 0].each do |flag|
        ENV["SIGFACTORY_POSITIONAL_RECORDS"] = flag
        status, out, err = Shop.sigfactory(root, "rbs")
        assert_equal 0, status, out + err
        written = File.read(File.join(root, "sig/sigfactory/parcel.rbs"))
        RBS::Parser.parse_signature(written)
        if flag == "1"
          assert_match(/def deliver: .*label: ::String/, written)
          assert_match(/def extract: .*(?:label:|:label =>) ::String/, written)
          assert_match(/def run: .*-> ::String$/, written)
          status, out, err = Shop.sigfactory(root, "check", "--no-baseline", "--frozen")
          assert_equal 0, status, out + err
        else
          assert_match(/def deliver: .*untyped fields/, written)
          assert_match(/def extract: .*untyped data/, written)
        end
      end
    end
  ensure
    ENV["SIGFACTORY_POSITIONAL_RECORDS"] = previous
  end
end
