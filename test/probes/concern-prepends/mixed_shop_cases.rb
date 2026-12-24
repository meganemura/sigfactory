# frozen_string_literal: true

# What the block puts in front gets a module of its own by another block, whose
# defs are in front too.
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "vendor/tracking/tracking.rb" => File.read(File.expand_path("../../fixture/shop/vendor/tracking/tracking.rb", __dir__))
      .lines.grep_v(/on_load\(:action_mailer\)/).join,
    "app/models/damp_kept.rb" => "module DampKept\n  extend ActiveSupport::Concern\n  included { prepend Front }\n\n  module Front\n    def size = 1\n  end\nend\n",
    "app/models/damp_loud.rb" => "module DampLoud\n  def title = 1\nend\nmodule DampMix\n  def self.included(base) = base.include(DampLoud)\nend\nDampKept::Front.then { |on| on.include(DampLoud) }\n",
    "app/models/damp_crate.rb" => "class DampCrate\n  DampLoud\n  include DampKept\n  def title = \"a\"\nend\n"
  }
}.freeze
CASES = [["a module that the one in front gets", nil, "1", "DampCrate#title"]].freeze
