# frozen_string_literal: true

require "test_helper"
require "tmpdir"

# A parameter of a public method of an app takes the
# union of what every call passes, where no text of a library or of Ruby may
# run the method with an argument. The classes here are invented; the shop
# boots with them. Each method's name says why its parameter has a type, or has none.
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

      def packed_by_a_string(size) = size

      def packed_by_a_schedule(size) = size

      def packed_by_a_setting(size) = size

      def packed_by_nobody(size) = size

      def packed_and_overridden(size) = size

      def self.packed_on_the_class(size) = size

      def deliver(size) = size

      # The libraries call only methods of this name that take nothing.
      def verified?(size) = size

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
  # Rails runs an action with no argument, which Ruby refuses before the body
  # of a method that needs one.
  SIZES = <<~RUBY
    class CrateSizesController < ActionController::Base
      def packed_in_an_action(size) = size

      def packed_with_a_label(size, label: "none") = [size, label]

      def packed_in_an_action_that_needs_nothing(size = nil) = size

      def index
        packed_in_an_action(1)
        packed_with_a_label("large")
        packed_in_an_action_that_needs_nothing(1)
      end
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
        packer.packed_by_a_string(1)
        packer.instance_eval("packed_by_a_string(:small)")
        packer.packed_by_a_schedule(1)
        packer.packed_by_a_setting(1)
        packer.packed_and_overridden(1)
        CratePacker.packed_on_the_class(1)
        packer.deliver(1)
        packer.verified?(1)
        packer.coerce(1)
        packer[1]
      end
    end
  RUBY
  TASK = "task(:pack_crates) { CratePacker.new.packed_by_a_task(\"large\") }\n"
  SCHEDULE = "pack:\n  command: CratePacker.new.packed_by_a_schedule('large')\n"
  SETTING = "size: <%= CratePacker.new.then { packed_by_a_setting('large') } %>\n"
  VIEW = "<%= CratePacker.new.packed_by_a_view(\"large\") %>\n"

  def test_a_public_parameter_takes_what_every_caller_passes
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      { "app/models/crate_packer.rb" => PACKER, "app/models/small_crate_packer.rb" => SMALL, "app/channels/crate_channel.rb" => CHANNEL, "app/controllers/crate_sizes_controller.rb" => SIZES,
        "app/models/crate_caller.rb" => CALLER, "lib/tasks/crates.rake" => TASK, "config/recurring.yml" => SCHEDULE, "config/crates.yml" => SETTING,
        "test/crate_tasks.rb" => "task :weigh_crates\n", "config/initializers/crate_alarm.rb" => "module CrateAlarm\n  def self.ring(size) = size\nend\n",
        "app/models/crate_bell.rb" => "class CrateBell\n  def self.ring = CrateAlarm.ring(1)\nend\n", "app/views/crates/_packed.html.erb" => VIEW }.each { |path, text| Probe.write(dir, path, text) }
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      assert_equal({ "packed_by_one_caller" => "::Integer",
                     "packed_by_two_callers" => "::Integer | ::String",
                     "packed_by_a_task" => "::Integer | ::String",
                     "packed_with_a_default" => "::Integer | ::String",
                     "packed_with_a_made_default" => "::Float",
                     "packed_through_an_unknown_value" => "::Symbol",
                     "packed_as_an_unknown_value_is" => "::Integer",
                     "verified?" => "::Integer",
                     "packed_in_an_action" => "::Integer",
                     "packed_with_a_label" => "::String",
                     "packed_in_an_action_that_needs_nothing" => "::Integer | nil",
                     "self.packed_on_the_class" => "::Integer" },
                   given(dir).reject { |_, type| %w[top untyped Value].include?(type) })
      _status, out, = Shop.sigfactory(dir, "assumed")
      assert_match(/^\d+ parameters of public methods: #{Regexp.escape(Sigfactory::Parameters::CLOSED_WORLD)}$/, out)
      # A check reads the tasks in a `.rb` file as Rake does, so what Rake gives them stays.
      assert_path_exists File.join(dir, "sig/sigfactory/_rake.rbs")
      # The checked code names a class that only an initializer defines.
      assert_path_exists File.join(dir, "sig/sigfactory/crate_alarm.rbs")
    end
  end

  HELPER = <<~RUBY
    module CratesHelper
      def crate_from_a_page(size) = size

      def crate_from_two_pages(size) = size

      def crate_from_code_and_a_page(size) = crate_from_a_helper(size)

      def crate_from_a_page_and_a_name(size) = size

      def crate_from_an_inline_page(size) = size

      def crate_from_a_page_unread(size) = size

      def crate_with_the_list_of_a_page(size) = size

      def crate_with_the_page(size) = size

      def crate_with_a_local_of_the_page(size) = size

      private

      def crate_from_a_helper(size) = size
    end
  RUBY
  CONTROLLER = <<~RUBY
    class CratesController < ActionController::Base
      def index
        helpers.crate_from_code_and_a_page("small")
      end

      def show
        render inline: "<%= crate_from_an_inline_page('large') %>"
      end
    end
  RUBY
  PAGE = <<~ERB
    <%= crate_from_a_page("large") %>
    <%= crate_from_two_pages("large") %>
    <%= crate_from_code_and_a_page("large") %>
    <%= crate_from_a_page_and_a_name("large") %>
    <%= [1].map { |size| public_send(:crate_from_a_page_and_a_name, size) } %>
    <%= crate_from_an_inline_page(1) %>
    <%= crate_from_a_page_unread(1) %>
    <%= crate_with_the_list_of_a_page([1]) %>
    <%= crate_with_the_page(self) %>
    <% size = 1 %>
    <% [2].each { size = "large" } %>
    <%= crate_with_a_local_of_the_page(size) %>
  ERB
  PARTIAL = "<%= crate_from_two_pages(1) %>\n"
  UNREAD = "%p= crate_from_a_page_unread('large')\n"

  # A template that the checker reads is a caller like any other.
  def test_a_helper_takes_what_every_page_passes
    Shop.require!(self)
    Dir.mktmpdir do |dir|
      Shop.copy(dir, database: true)
      { "app/helpers/crates_helper.rb" => HELPER, "app/controllers/crates_controller.rb" => CONTROLLER, "app/views/crates/index.html.erb" => PAGE,
        "app/views/crates/_size.html.erb" => PARTIAL, "app/views/crates/_unread.html.haml" => UNREAD }.each { |path, text| Probe.write(dir, path, text) }
      File.write(File.join(dir, Sigfactory::Init::CONFIG), "\nSigfactory.infer_types = true\n", mode: "a")
      types = given(dir, %w[crates_helper])
      assert_equal({ "crate_from_a_page" => "::String",
                     "crate_from_two_pages" => "::Integer | ::String",
                     "crate_from_code_and_a_page" => "::String",
                     "crate_with_the_list_of_a_page" => "::Array[untyped]",
                     "crate_from_a_helper" => "::String" },
                   types.reject { |_, type| %w[top untyped Value].include?(type) }, "[Value] (Value) -> Value says that a method gives back what it takes")
      assert_equal 10, types.size
    end
  end

  # The type of the first parameter of each method that the files write, where
  # the calls give one: `top` comes from a body that takes any value.
  def given(dir, names = %w[crate_packer small_crate_packer crate_channel crate_sizes_controller])
    status, _out, err = Shop.sigfactory(dir, "rbs")
    assert_equal 0, status, err
    names.flat_map do |name|
      File.read(File.join(dir, "sig/sigfactory/#{name}.rbs")).scan(/def ((?:self\.)?[\w\[\]?]+): (?:\[Value\] )?\(\??(.*?) size[,)]/)
    end.to_h.reject { |_, type| type == "top" }
  end
end
