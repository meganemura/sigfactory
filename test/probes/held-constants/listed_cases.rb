# frozen_string_literal: true

# `[Tin].each { |kind| kind.include Lid }` and `Tin.class_eval { include Lid }`
# in a booted app. Front stands ahead of Base's own methods, so a module that
# goes into Front answers `size` there. In each form Tin is Front under
# another name. Each case has names of its own, so one takes nothing from
# another. In the form of bin/probe, and `ruby listed_cases.rb` runs the same
# files with Ruby alone.
LIST = "[TinZZ].each { |kind| kind.include LidZZ }\n"
EVAL = "TinZZ.class_eval { include LidZZ }\n"
OTHER = "module OtherZZ\nend\n"
FORMS = {
  "control: another module" => "[OtherZZ].each { |kind| kind.include LidZZ }\n",
  "control: class_eval of another" => "OtherZZ.class_eval { include LidZZ }\n",
  "itself" => "[FrontZZ].each { |kind| kind.include LidZZ }\n",
  "itself, class_eval" => "FrontZZ.class_eval { include LidZZ }\n",
  "a constant for it" => "TinZZ = FrontZZ\n",
  "a constant from a list" => "TinZZ = [FrontZZ].first\n",
  "a constant from a condition" => "TinZZ = ENV[\"NONE\"] ? OtherZZ : FrontZZ\n",
  "a constant written with another" => "TinZZ, RestZZ = FrontZZ, 1\n",
  "a constant by ||=" => "TinZZ ||= FrontZZ\n",
  "a constant from a method" => "class WayZZ\n  def self.pick = FrontZZ\nend\nTinZZ = WayZZ.pick\n",
  "a constant by const_set" => "class WayZZ\n  const_set(:TinZZ, FrontZZ)\n  CODE\nend\n",
  "a constant for its module" => "WayZZ = OutZZ\nWayZZ::Front.then { |front| FrontZZ.include(front) }\n[WayZZ::Front].each { |kind| kind.include LidZZ }\n",
  "a constant of the superclass" => "class TopZZ\n  TinZZ = FrontZZ\nend\nclass WayZZ < TopZZ\n  CODE\nend\n",
  "a constant of a module it includes" => "module TopZZ\n  TinZZ = FrontZZ\nend\nclass WayZZ\n  include TopZZ\n  CODE\nend\n",
  "the name of another module" => "module WayZZ\n  OtherZZ = FrontZZ\n  CODEOTHER\nend\n",
  "a module that it includes" => "module TinZZ\nend\nFrontZZ.include(TinZZ)\n",
  "a module that includes it all" => "module TinZZ\n  def self.include(*all) = FrontZZ.include(*all)\nend\n",
  "a block in the block" => "OtherZZ.class_eval { [FrontZZ].each { |kind| kind.include LidZZ } }\n",
  "class_exec with an argument" => "OtherZZ.class_exec(FrontZZ) { |kind| kind.include LidZZ }\n",
  "a second parameter" => "[OtherZZ].each { |kind, front = FrontZZ| front.include LidZZ }\n",
  "a statement before" => "[OtherZZ].each { |kind| kind = FrontZZ; kind.include LidZZ }\n",
  "a parameter with a default place" => "[OtherZZ].each { |kind| (kind = FrontZZ).include LidZZ }\n",
  "a splat in the list" => "[*[FrontZZ]].each { |kind| kind.include LidZZ }\n",
  "a list of lists" => "[[FrontZZ]].each { |(kind)| kind.include LidZZ }\n",
  "each on a constant list" => "LISTZZ = [FrontZZ].freeze\nLISTZZ.each { |kind| kind.include LidZZ }\n"
}.freeze
only = ENV["ONLY"] && Regexp.new(ENV["ONLY"])
files = {}
at = -1
rows = FORMS.flat_map do |name, code|
  forms = code.match?(/LidZZ/) ? { name => code } : { "#{name}, a list" => LIST, "#{name}, class_eval" => EVAL }.transform_values { |use| code.include?("CODE") ? code.sub("CODEOTHER", use.gsub("TinZZ", "OtherZZ").chomp).sub("CODE", use.chomp) : code + use }
  forms.filter_map do |form, text|
    at += 1
    next if only && !form.match?(only)

    tag = "K#{(97 + at / 26).chr}#{(97 + at % 26).chr}"
    fill = ->(each) { each.gsub("ZZ", tag).gsub("zz", tag.downcase) }
    { "base_zz" => "class BaseZZ\n  prepend FrontZZ\n  def size_zz = 1\nend\n", "front_zz" => "module FrontZZ\nend\n", "out_zz" => "module OutZZ\n  module Front\n  end\nend\n", "lid_zz" => "module LidZZ\n  def size_zz = :odd\nend\n", "other_zz" => OTHER }
      .each { |file, body| files[fill.("app/models/#{file}.rb")] = fill.(body) }
    files[fill.("test/lists/list_zz.rb")] = fill.(text)
    [form, nil, form.start_with?("control") ? "1" : ":odd", fill.("BaseZZ#size_zz")]
  end
end
tracking = File.expand_path("test/fixture/shop/vendor/tracking/tracking.rb", ENV.fetch("SIGFACTORY", Dir.pwd))
SHOP = { "write" => files.merge("vendor/tracking/tracking.rb" => File.readlines(tracking).grep_v(/on_load\(:action_mailer\)/).join) }.freeze
CASES = rows.freeze
if $PROGRAM_NAME == __FILE__
  files.sort_by { |path, _| [path.include?("front") ? 0 : 1, path] }.each { |path, text| TOPLEVEL_BINDING.eval(text) rescue puts("#{path}: #{$!.message}") }
  rows.each { |name, _, said, target| value = Object.const_get(target[/\A\w+/]).new.public_send(target[/\w+\z/]).inspect; puts "#{name}: #{value}" if value != said }
end
