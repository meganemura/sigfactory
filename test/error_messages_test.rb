# frozen_string_literal: true

require "test_helper"

class ErrorMessagesTest < Minitest::Test
  def test_full_messages_tracks_copy_writer
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      # Shop ships an unloaded prepend that replaces full_messages.
      Probe.write(dir, "app/services/overrides/error_summary_override.rb", "# stock Errors\n")
      path = File.join(dir, "sig/sigfactory/active_model/errors.rbs")
      probe = "app/models/message_probe.rb"
      Probe.write(dir, probe, <<~SRC)
        class MessageProbe
          def joined = ActiveModel::Errors.new(self).full_messages.join(",")
        end
      SRC
      assert_equal 0, Shop.sigfactory(dir, "facts").first
      read = lambda do
        status, out, err = Shop.sigfactory(dir, "rbs")
        assert_equal 0, status, out + err
        File.readlines(path, chomp: true).grep(/^  def full_messages:/)
      end
      assert_equal ["  def full_messages: () -> ::Array[untyped]"], read.call
      status, out, err = Shop.sigfactory(dir, "check", "--no-baseline", probe)
      assert_equal 0, status, out + err
      Probe.write(dir, "app/models/message_write.rb", <<~SRC)
        class MessageWrite
          def change(errors, other) = errors.copy!(other)
        end
      SRC
      assert_equal ["  def full_messages: () ?{ (untyped) -> untyped } -> untyped"], read.call
      Probe.write(dir, "app/models/message_write.rb", <<~SRC)
        class MessageWrite
          def change(errors) = errors.objects.define_singleton_method(:map) { 7 }
        end
      SRC
      assert_equal ["  def full_messages: () ?{ (untyped) -> untyped } -> untyped"], read.call
      Probe.write(dir, "app/models/message_write.rb", <<~SRC)
        class MessageWrite
          def change(errors) = errors.define_singleton_method(:errors) { 7 }
        end
      SRC
      assert_equal ["  def full_messages: () ?{ (untyped) -> untyped } -> untyped"], read.call
    end
  end
end
