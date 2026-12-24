# frozen_string_literal: true

# Reads ActionText::ContentHelper.sanitizer on the installed Action Text, as
# its file leaves it and after the engine's write with each vendor.
#
# Boundary: it makes no application, so it does the engine's write itself.
# It puts the sanitizer back, since other conformances share the process.

require_relative "../../../conformance"

Contracts::Conformance.run("content_sanitizer", application: false, plan: :required) do |check|
  # Action View 7.2 names URI and does not require it.
  require "uri"
  require "action_view"
  require "action_text"
  require File.join(Gem.loaded_specs.fetch("actiontext").full_gem_path, "app/helpers/action_text/content_helper") unless ActionText.const_defined?(:ContentHelper)

  helper = ActionText::ContentHelper
  first = helper.sanitizer
  check.observing do
    written = [Rails::HTML4::Sanitizer, Rails::HTML5::Sanitizer].map do |vendor|
      helper.sanitizer = vendor.safe_list_sanitizer.new
      helper.sanitizer.class.name
    end
    check.saw(classes: [Rails::HTML4::Sanitizer.safe_list_sanitizer.name, *written])
  ensure
    helper.sanitizer = first
  end
  check.holds("the file leaves a safe list sanitizer") { [Rails::HTML4::SafeListSanitizer, Rails::HTML5::SafeListSanitizer].any? { first.instance_of?(_1) } }
end
