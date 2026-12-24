# frozen_string_literal: true

require "test_helper"

# A module of the app that an initializer mixes into a class of a library:
# self in its defs is that class, and no signature of the app names it, so
# its file stays for the note that a check writes into the module.
class NoteClassShopTest < Minitest::Test
  OUTAGE = <<~RUBY
    module OutageAnswer
      def show = outage? ? head(:service_unavailable) : super

      private

      def outage?
        request.headers["X-Outage"].present?
      end

      def slip = haed(:ok)
    end
  RUBY
  MIXED = <<~RUBY
    Rails.application.config.to_prepare do
      Rails::HealthController.prepend OutageAnswer
    end
  RUBY

  def test_a_class_that_only_an_initializer_names_stays_for_the_note
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      Probe.write(dir, "app/controllers/concerns/outage_answer.rb", OUTAGE)
      Probe.write(dir, "config/initializers/outage.rb", MIXED)
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      status, _out, err = Shop.sigfactory(dir, "rbs")
      assert_equal 0, status, err
      _status, out, = Shop.sigfactory(dir, "check", "--no-baseline")
      assert_equal ["app/controllers/concerns/outage_answer.rb:10:13: [error] Type `::Rails::HealthController` does not have method `haed`\n"], out.lines.grep(/outage/)
    end
  end
end
