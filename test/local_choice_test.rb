# frozen_string_literal: true

require "test_helper"

class LocalChoiceTest < Minitest::Test
  def test_an_ordinary_constructor_can_feed_a_private_keyword
    skip unless Sigfactory::ScarpProject.available? && Sigfactory::ScarpProject.with_fixes_supported?

    Dir.mktmpdir do |root|
      Probe.write(root, "parcel.gemspec", 'Gem::Specification.new { |s| s.name = "parcel" }')
      Probe.write(root, "lib/reader.rb", <<~SOURCE)
        class Packet
          def initialize(user, rows)
            @user = user
            @rows = rows
          end
        end
        class Reader
          def run(user, rows)
            docs = Packet.new(user, rows)
            deliver(docs: docs)
          end
          private
          def deliver(docs:) = docs
        end
      SOURCE
      assert_equal 0, Shop.sigfactory(root, "init").first
      File.write(File.join(root, "config/sigfactory.rb"), "Sigfactory.types_from_bodies = true\n")
      switch = "SIGFACTORY_LOCAL_CHOICE"
      previous = ENV[switch]
      begin
        %w[0 1 0].each do |mode|
          ENV[switch] = mode
          status, out, err = Shop.sigfactory(root, "rbs")
          assert_equal 0, status, out + err
          text = File.read(File.join(root, "sig/sigfactory/reader.rbs"))
          expected = mode == "1" ? "::Packet" : "untyped"
          assert_includes text, "deliver: (docs: #{expected})"
          status, out, err = Shop.sigfactory(root, "check", "--no-baseline", "--frozen")
          assert_equal 0, status, out + err
        end
      ensure
        ENV[switch] = previous
      end
    end
  end

  def test_matching_constructor_name_and_result_do_not_prove_overload_agreement
    skip unless Sigfactory::ScarpProject.available? && Sigfactory::ScarpProject.with_fixes_supported?

    Dir.mktmpdir do |root|
      Probe.write(root, "Steepfile", "target :probe do\n  check 'probe.rb'\n  signature 'probe.rbs'\nend\n")
      Probe.write(root, "probe.rbs", <<~RBS)
        class Explicit
          def self.new: (true) -> Explicit
                      | (false) -> nil
        end
        class Reader
          def choose: (untyped) -> untyped
          def forward: (untyped) -> untyped
        end
      RBS
      Probe.write(root, "probe.rb", <<~SOURCE)
        class Reader
          def choose(flag)
            packet = Explicit.new(flag)
            forward(packet)
          end
        end
      SOURCE
      switch = "SIGFACTORY_LOCAL_CHOICE"
      previous = ENV[switch]
      begin
        ENV[switch] = "1"
        project = Sigfactory::ScarpProject.new(root)
        assert_equal "untyped", project.local_writes.first.type
        calls = project.calls
        assert_equal "untyped", calls.find { _1.name == "forward" }.arguments.first.last
      ensure
        ENV[switch] = previous
      end
    end
  end
end
