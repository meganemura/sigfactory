# frozen_string_literal: true

# Callbacks that the chain of the booted app does not say right: a line that runs in production alone, one that
# code adds to a controller once the app is up, and the method that names a layout, which runs when an earlier
# callback renders. Each controller has names of its own, since a name that one line leaves open is open for all.
controller = lambda do |name, lines, early: nil|
  low = name.downcase
  <<~RUBY
    class #{name}Controller < ActionController::Base
    #{lines.gsub("LOAD", "load_#{low}").gsub("COPY", "copy_#{low}").gsub(/^/, "  ")}
      def show = (head(:ok) unless performed?)

      def copy_#{low}
        $got ||= [@given]
        @given
      end

      private def load_#{low} = @given = 7
    #{"  private def early_#{low} = render(plain: \"x\", layout: true)" if early}
    end
  RUBY
end
dispatch = lambda do |name, before = ""|
  "$got = nil; #{before}c = #{name}Controller.new; begin; c.dispatch(:show, ActionDispatch::Request.new(Rack::MockRequest.env_for(\"/\")), ActionDispatch::Response.new); rescue ArgumentError; nil; end; $got&.first"
end
steady = "before_action :LOAD\nbefore_action :COPY"
SHOP = {
  "write" => {
    "app/controllers/sure_controller.rb" => controller.("Sure", steady),
    "app/controllers/beside_controller.rb" => controller.("Beside", "#{steady}\nbefore_action(:other_beside) if Rails.env.production?"),
    "app/controllers/told_controller.rb" => controller.("Told", "extend Loading\nloads_first :LOAD\nbefore_action :COPY"),
    "app/controllers/sent_controller.rb" => controller.("Sent", "before_action :LOAD\nsend(:prepend_before_action, :COPY) if Rails.env.production?"),
    "app/controllers/dropped_controller.rb" => controller.("Dropped", "#{steady}\nskip_before_action(:LOAD) if Rails.env.production?"),
    "app/controllers/unless_controller.rb" => controller.("Unless", "before_action(:LOAD) unless Rails.env.production?\nbefore_action :COPY"),
    "app/controllers/anded_controller.rb" => controller.("Anded", "before_action :LOAD\nRails.env.production? && prepend_before_action(:COPY)"),
    "app/controllers/mixed_controller.rb" => controller.("Mixed", "before_action :LOAD\ninclude Copying if Rails.env.production?"),
    "app/controllers/framed_controller.rb" => controller.("Framed", "before_action :early_framed\nbefore_action :LOAD\nlayout :COPY", early: true),
    "app/controllers/concerns/copying.rb" => "module Copying\n  extend ActiveSupport::Concern\n  included { prepend_before_action :copy_mixed }\nend\n",
    "app/controllers/concerns/loading.rb" => "module Loading\n  def loads_first(name) = prepend_before_action(name)\nend\n"
  }
}.freeze
CASES = [
  ["a callback after the one that writes (right)", dispatch.("Sure"), "7", "SureController#copy_sure"],
  ["another callback in production alone (right)", dispatch.("Beside"), "7", "BesideController#copy_beside"],
  ["a macro of the app's, in the class body (right)", dispatch.("Told"), "7", "ToldController#copy_told"],
  ["a callback sent in production alone", dispatch.("Sent", "SentController.prepend_before_action(:copy_sent); "), "nil", "SentController#copy_sent"],
  ["a callback taken away in production", dispatch.("Dropped", "DroppedController.skip_before_action(:load_dropped); "), "nil", "DroppedController#copy_dropped"],
  ["a callback that production lacks", dispatch.("Unless", "UnlessController.skip_before_action(:load_unless); "), "nil", "UnlessController#copy_unless"],
  ["a callback after `&&`", dispatch.("Anded", "AndedController.prepend_before_action(:copy_anded); "), "nil", "AndedController#copy_anded"],
  ["a concern mixed in for production alone", dispatch.("Mixed", "MixedController.include(Copying); "), "nil", "MixedController#copy_mixed"],
  ["the method that names a layout, after an early render", dispatch.("Framed"), "nil", "FramedController#copy_framed"]
].freeze
