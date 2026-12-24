# frozen_string_literal: true

# A concern prepends a module of its own in its `included` block, and a class
# gets it there. The module's names are in sight, so the defs of those names
# alone stay untyped. The shop's vendored library mixes modules of its own into
# Rails, so this copy goes without that.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "vendor/tracking/tracking.rb" => File.read(File.expand_path("../../fixture/shop/vendor/tracking/tracking.rb", __dir__))
      .lines.grep_v(/on_load\(:action_mailer\)/).join,
    "app/models/dry_kept.rb" => "module DryKept\n  extend ActiveSupport::Concern\n  included do\n    prepend Front\n    include DryKind\n  end\n\n  module Front\n    def title = 1\n  end\nend\n",
    "app/models/dry_kind.rb" => "module DryKind\n  def kind = 1\nend\n",
    "app/models/dry_crate.rb" => "class DryCrate\n  include DryKept\n  def title = \"a\"\n  def size = 1\n  def pick(big) = \"b\".send(big ? :upcase : :downcase)\nend\n",
    "app/models/dry_apart.rb" => "class DryApart\n  def title = \"a\"\n  def kind = \"k\"\n  def size = 1\n  def self.go = include(DryKept)\nend\n",
    "spec/dry_spec.rb" => "require \"rspec\"\nRSpec.configure do |config|\n  config.include ActiveSupport::Testing::TimeHelpers\nend\nRSpec.describe DryCrate do\n  include ActionView::Helpers::TagHelper\n\n  context \"inside\" do\n    include ActionView::Helpers::UrlHelper\n    it(\"has it\") { expect(DryCrate.ancestors).to include(DryKept, Comparable) }\n  end\nend\n"
  }
}.freeze
CASES = [
  ["the name in front, in the class", nil, "1", "DryCrate#title"],
  ["the name in front, in a class that gets it later", nil, "1", "DryApart#title"],
  ["right, another name", nil, "1", "DryCrate#size"],
  ["right, another name in the other class", nil, "1", "DryApart#size"]
].freeze
