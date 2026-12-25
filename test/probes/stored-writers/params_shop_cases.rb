# frozen_string_literal: true

# `params` in a class that is no controller may be any object, and what its
# `permit` gives may hold a key that no text spells. The object answers by
# method_missing, since a def named `permit` would hold every form at once.
# [name, nil, run-time value, target]
RECORD = lambda do |word|
  "class #{word.capitalize} < ApplicationRecord\n  self.table_name = \"line_items\"\n  attr_accessor :#{word}\n  def self.kept = new.tap { _1.#{word} = 7 }\nend\n"
end
LOOSE = "class LooseRow\n  def initialize(held) = @held = held\n  def method_missing(*) = @held\n  def respond_to_missing?(*) = true\nend\n"
MAKE = ->(word) { "def make = #{word.capitalize}.new(params.permit(:quantity))" }
FORMS = {
  "kpra" => ["the parameters of a request", "7", "app/controllers/kpras_controller.rb", ->(w) { "class KprasController < ActionController::Base\n  #{MAKE.(w)}\nend\n" }],
  "kprb" => ["params is a member of a Struct", "\"s\"", "app/models/kprb_maker.rb", ->(w) { "KprbMaker = Struct.new(:params) do\n  #{MAKE.(w)}\nend\n" }],
  "kprc" => ["params is a reader", "\"s\"", "app/models/kprc_maker.rb", ->(w) { "class KprcMaker\n  attr_reader :params\n  def initialize(params) = @params = params\n  #{MAKE.(w)}\nend\n" }],
  "kprd" => ["params is a member of a Data", "\"s\"", "app/models/kprd_maker.rb", ->(w) { "KprdMaker = Data.define(:params) do\n  #{MAKE.(w)}\nend\n" }],
  "kpre" => ["params is an attribute", "\"s\"", "app/models/kpre_maker.rb", ->(w) { "class KpreMaker\n  include ActiveModel::Model\n  include ActiveModel::Attributes\n  attribute :params\n  #{MAKE.(w)}\nend\n" }],
  "kprf" => ["params is handed on", "\"s\"", "app/models/kprf_maker.rb", ->(w) { "class KprfMaker\n  delegate :params, to: :@one\n  def initialize(one) = @one = one\n  #{MAKE.(w)}\nend\n" }],
  "kprg" => ["a reader of a controller", "\"s\"", "app/controllers/kprgs_controller.rb", ->(w) { "class KprgsController < ActionController::Base\n  attr_reader :params\n  #{MAKE.(w)}\nend\n" }],
  "kprh" => ["a class made in a method of a controller", "\"s\"", "app/controllers/kprhs_controller.rb", lambda { |w|
    "class KprhsController < ActionController::Base\n  def show\n    row = Class.new do\n      attr_reader :params\n      def initialize(params) = @params = params\n      #{MAKE.(w)}\n    end\n    row.new(params[:row]).make\n    head :ok\n  end\nend\n"
  }]
}.freeze
SHOP = { "config" => "\nSigfactory.infer_types = true\n", "write" => FORMS.reduce({ "app/models/loose_row.rb" => LOOSE }) { |files, (word, (_, _, path, body))| files.merge("app/models/#{word}.rb" => RECORD.(word), path => body.(word)) } }.freeze
CASES = FORMS.map { |word, (name, value, _, _)| [name, nil, value, "#{word.capitalize}##{word}"] }.freeze
