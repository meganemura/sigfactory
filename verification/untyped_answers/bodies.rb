# frozen_string_literal: true

# Writes lib/sigfactory/untyped_answers.json: which of Ruby's own methods
# give the type of a listed name, and which of the bodies that the reader
# cannot settle were read (review.rb), each by its digest:
#   ruby verification/untyped_answers/bodies.rb native-3.4.json native-4.0.json -- FOLDER...
# A folder is a gem's, or Ruby's own library. It prints each reviewed name
# that no folder holds, and each body of Rails or Ruby that is not reviewed.
# A digest that the file holds already stays, so another version of a gem
# is added by its folder alone. Read the body first: the review speaks of
# every body of its name and owner.

require "json"
$LOAD_PATH.unshift(File.expand_path("../../lib", __dir__))
require "sigfactory/untyped_answers"
require_relative "review"

Answers = Sigfactory::UntypedAnswers
native, folders = ARGV.slice_before("--").to_a.then { |first, rest| [first, rest.drop(1)] }
old = File.file?(Answers::READ_FILE) ? JSON.parse(File.read(Answers::READ_FILE)) : { "bodies" => {} }
grades = %w[type nil other]
owners = native.map { JSON.parse(File.read(_1)).fetch("owners") }.reduce do |one, two|
  one.merge(two) { |_, a, b| a.merge(b) { |_, x, y| [x, y].map(&:split).then { |all| [all.map(&:first).max_by { |grade| grades.index(grade) }, *all.flat_map { _1.drop(1) }.uniq].join(" ") } } }
end
# The methods of libraries that are written in C or copied from Object, by
# their sources: each returns Qtrue or Qfalse, a String, or raises.
{
  "is_a?" => %w[ActiveRecord::Promise], "respond_to?" => %w[ActiveRecord::Promise], 
  "blank?" => %w[Nokogiri::XML::Node], "key?" => %w[Nokogiri::XML::Node], "include?" => %w[Nokogiri::XML::NodeSet], "empty?" => %w[Nokogiri::HTML4::ElementDescription]
}.each { |name, names| names.each { |owner| (owners[name] ||= {})[owner] = "type" } }
owners["to_s"]["Ractor"] = "type inspect"
# Active Support gives Symbol its `name`, and an attribute of Nokogiri has
# the `content` of a node, a String in C.
owners["to_s"]["Symbol"] = "type name"
owners["to_s"]["Nokogiri::XML::Attr"] = "type content"
owners["to_i"]["ARGF.class"] = "type fileno"
# Ruby's own gives an Integer or nil. Every Regexp and String gives a bool.
owners["match?"]["StringScanner"] = "apart"
reviewed = { "type" => Review::TYPE, "nil" => Review::NIL, "apart" => Review::APART }.flat_map { |gives, rows| rows.map { |key, claim| [key, gives, claim] } }
bodies = reviewed.to_h { |key, gives, claim| [key, { "gives" => gives, "claim" => claim, "digests" => old["bodies"].dig(key, "digests") || [] }] }
folders.each do |folder|
  Dir.glob("**/*.rb", base: folder).sort.each do |path|
    next if path.match?(%r{(\A|/)(test|spec|templates)/})

    text = File.read(File.join(folder, path), encoding: "UTF-8")
    next unless text.valid_encoding?

    Answers.open(text).each do |found|
      key = "#{found.name} #{found.owner}"
      if (body = bodies[key]) then body["digests"] |= [Answers.digest(found, text)]
      elsif Answers.always?(found.owner) then warn "not reviewed: #{key} #{path}:#{found.line} #{found.gives.to_s.gsub(/\s+/, " ")[0, 80]}"
      end
    end
  end
end
bodies.each { |key, body| warn "no body: #{key}" if body["digests"].empty? }
File.write(Answers::READ_FILE, "#{JSON.pretty_generate("native" => owners.sort.to_h, "bodies" => bodies.sort.to_h.transform_values { _1.merge("digests" => _1["digests"].sort) })}\n")
