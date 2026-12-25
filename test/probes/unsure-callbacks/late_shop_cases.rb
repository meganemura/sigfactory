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
    "app/controllers/told_controller.rb" => controller.("Told", "extend Loading\nloads_first :LOAD\nbefore_action :COPY"),
    "app/controllers/later_controller.rb" => controller.("Later", "before_action :LOAD"),
    "app/controllers/macro_controller.rb" => controller.("Macro", "extend Loading\nbefore_action :LOAD"),
    "app/controllers/concerns/loading.rb" => "module Loading\n  def loads_first(name) = prepend_before_action(name)\nend\n",
    "app/models/changes_later.rb" => "class ChangesLater\n  def self.go = LaterController.prepend_before_action(:copy_later)\n  def self.macro = MacroController.loads_first(:copy_macro)\nend\n"
  }
}.freeze
CASES = [
  ["a callback after the one that writes (right)", dispatch.("Sure"), "7", "SureController#copy_sure"],
  ["a macro of the app's, in the class body (right)", dispatch.("Told"), "7", "ToldController#copy_told"],
  ["a callback added while the app runs", dispatch.("Later", "ChangesLater.go; "), "nil", "LaterController#copy_later"],
  ["a macro of the app's, called while the app runs", dispatch.("Macro", "ChangesLater.macro; "), "nil", "MacroController#copy_macro"],
].freeze
