# frozen_string_literal: true

# Asks `Guarded` about a before callback that hands its variable to a method, and lets Ruby run each text on a controller
# made of a few lines: a callback that calls `render`, `head`, or `redirect_to`, or that raises, ends the request.
# WRONG: the action has a note that says the variable holds a value, and the run read nil there.
#
#   BUNDLE_GEMFILE=<checkout>/Gemfile bundle exec ruby texts.rb CHECKOUT
$LOAD_PATH.unshift("#{ARGV.fetch(0)}/lib")
require "sigfactory"
require "sigfactory/cli"

BASE = <<~RUBY
  class ParcelsController < ApplicationController
    before_action :find_parcel, only: [:show]

    def show
      saw(@parcel)
      @parcel.label
    end

    private

    def find_parcel
      @parcel = Parcel.find_by(code: params[:code])
      refuse(@parcel)
    end

    def refuse(parcel)
      head(:not_found) unless parcel
    end
  end
RUBY

CALL = "refuse(@parcel)\n"
REFUSE = "  def refuse(parcel)\n    head(:not_found) unless parcel\n  end\n"
HEAD = "head(:not_found) unless parcel"

def call(to) = { CALL => "#{to}\n" }
def refuse(to) = { REFUSE => "#{to.gsub(/^(?=.)/, "  ")}\n" }

FORMS = {
  "right" => {}, "right, a stop with raise" => { HEAD => "raise(\"none\") unless parcel" }, "right, else" => { HEAD => "if parcel\n      log\n    else\n      head(:not_found)\n    end" },
  "right, a safe question" => { HEAD => "head(:not_found) if !parcel&.label" }, "right, and" => { HEAD => "head(:not_found) unless parcel && params[:x]" },
  "right, two methods" => refuse("def refuse(given) = deny(given)\n\ndef deny(parcel)\n  head(:not_found) unless parcel\nend"),
  "right, a value of the call" => call("refuse(@parcel) && log"), "right, self" => call("self.refuse(@parcel)"),
  "default writes it" => refuse("def refuse(parcel, other = (parcel = 1))\n  #{HEAD}\nend"),
  "keyword default writes it" => refuse("def refuse(parcel, other: (parcel ||= 1))\n  #{HEAD}\nend"),
  "two underscores" => { **refuse("def refuse(_, _)\n  head(:not_found) unless _\nend"), **call("refuse(1, @parcel)") },
  "an argument clears it" => { **refuse("def refuse(parcel, other)\n  #{HEAD}\nend\n\ndef forget = (@parcel = nil)"), **call("@parcel ||= 1\n    refuse(@parcel, forget)") },
  "an argument clears it by set" => { **refuse("def refuse(parcel, other)\n  #{HEAD}\nend"), **call("@parcel = 1\n    refuse(@parcel, instance_variable_set(:@parcel, nil))") },
  "a splat argument clears it" => { **refuse("def refuse(parcel, *other)\n  #{HEAD}\nend\n\ndef forget = [@parcel = nil]"), **call("@parcel = 1\n    refuse(@parcel, *forget)") },
  "a keyword argument clears it" => { **refuse("def refuse(parcel, other:)\n  #{HEAD}\nend\n\ndef forget = (@parcel = nil)"), **call("@parcel = 1\n    refuse(@parcel, other: forget)") },
  "a block argument clears it" => { **refuse("def refuse(parcel, &)\n  #{HEAD}\nend\n\ndef forget = (@parcel = nil)"), **call("@parcel = 1\n    refuse(@parcel, &forget)") },
  "optional ahead" => { **refuse("def refuse(other = 1, parcel)\n  #{HEAD}\nend"), **call("refuse(@parcel, 1)") },
  "required after optional" => { **refuse("def refuse(parcel, other = 1, last)\n  head(:not_found) unless last\nend"), **call("refuse(1, @parcel)") },
  "a pair" => { **refuse("def refuse((parcel, other))\n  #{HEAD}\nend"), **call("refuse([1, @parcel])") },
  "the other place" => { **refuse("def refuse(first, parcel)\n  #{HEAD}\nend"), **call("refuse(@parcel, 1)") },
  "a rescue around the call" => { HEAD => "raise(\"none\") unless parcel", **call("begin\n      refuse(@parcel)\n    rescue StandardError\n      log\n    end") },
  "a rescue modifier" => { HEAD => "raise(\"none\") unless parcel", **call("refuse(@parcel) rescue nil") },
  "a rescue in it" => refuse("def refuse(parcel)\n  raise(\"none\") unless parcel\nrescue StandardError\n  nil\nend"),
  "an ensure that returns" => refuse("def refuse(parcel)\n  raise(\"none\") unless parcel\nensure\n  return\nend"),
  "an ensure around the call" => { HEAD => "raise(\"none\") unless parcel", "refuse(@parcel)\n  end" => "refuse(@parcel)\n  ensure\n    return true\n  end" },
  "an ensure that clears" => refuse("def refuse(parcel)\n  #{HEAD}\nensure\n  @parcel = nil\nend"),
  "clears after the test" => { HEAD => "#{HEAD}\n    @parcel = nil", CALL => "@parcel = 1\n    refuse(@parcel)\n" },
  "clears in the next one" => refuse("def refuse(given)\n  deny(given)\n  @parcel = nil\nend\n\ndef deny(parcel)\n  #{HEAD}\nend"),
  "clears through a method" => { **refuse("def refuse(parcel)\n  #{HEAD}\n  forget\nend\n\ndef forget = (@parcel = nil)"), CALL => "@parcel = 1\n    refuse(@parcel)\n" },
  "clears through a yield" => { **refuse("def refuse(parcel)\n  #{HEAD}\n  yield\nend"), **call("@parcel = 1\n    refuse(@parcel) { @parcel = nil }") },
  "clears through a proc" => { **refuse("def refuse(parcel, other)\n  #{HEAD}\n  other.call\nend"), **call("@parcel = 1\n    refuse(@parcel, -> { @parcel = nil })") },
  "clears through a proc kept" => { **refuse("def refuse(parcel, other)\n  #{HEAD}\n  other.call\nend"), **call("@parcel = 1\n    forget = -> { @parcel = nil }\n    refuse(@parcel, forget)") },
  "clears through self" => { **refuse("def refuse(parcel, other)\n  #{HEAD}\n  other.instance_variable_set(:@parcel, nil)\nend"), **call("@parcel = 1\n    refuse(@parcel, self)") },
  "returns first" => { HEAD => "return if params[:code].nil?\n    #{HEAD}" }, "returns in a block" => { HEAD => "[1].each { return }\n    #{HEAD}" },
  "a stop in a block" => { HEAD => "[].each { head(:not_found) } unless parcel" }, "a stop in a lambda" => { HEAD => "stop = -> { head(:not_found) } unless parcel" },
  "a stop in a loop" => { HEAD => "while params[:x]\n      head(:not_found) unless parcel\n    end" }, "a break ahead" => { HEAD => "loop do\n      break\n      raise(\"none\") unless parcel\n    end" },
  "next in a block" => { HEAD => "tap { next unless parcel }" }, "a def in it" => { HEAD => "def later(parcel) = (#{HEAD})" },
  "block parameter" => { HEAD => "[1].each { |parcel| #{HEAD} }" }, "block local" => { HEAD => "[1].each { |x; parcel| parcel = x\n      #{HEAD} }" },
  "or write" => { HEAD => "parcel ||= 1\n    #{HEAD}" }, "write in the test" => { HEAD => "head(:not_found) unless (parcel = 1)" },
  "multi write" => { HEAD => "parcel, other = 1, 2\n    #{HEAD}" }, "for" => { HEAD => "for parcel in [1] do log end\n    #{HEAD}" },
  "rescue write" => { HEAD => "begin\n      raise(\"x\")\n    rescue StandardError => parcel\n      log\n    end\n    #{HEAD}" },
  "named capture" => { HEAD => "/(?<parcel>.)/ =~ \"a\"\n    #{HEAD}" }, "pattern" => { HEAD => "{ parcel: 1 } => { parcel: }\n    #{HEAD}" }, "find pattern" => { HEAD => "[1] => [*, Integer => parcel, *]\n    #{HEAD}" },
  "binding" => { HEAD => "binding.local_variable_set(:parcel, 1)\n    #{HEAD}" }, "binding of a block" => { HEAD => "proc {}.binding.local_variable_set(:parcel, 1)\n    #{HEAD}" },
  "binding by send" => { HEAD => "send(:binding).local_variable_set(:parcel, 1)\n    #{HEAD}" }, "binding by a method object" => { HEAD => "(-> { parcel }).then { |b| b.public_send(:binding).local_variable_set(:parcel, 1) }\n    #{HEAD}" },
  "binding in a helper" => { **refuse("def refuse(parcel)\n  fill { parcel }\n  #{HEAD}\nend\n\ndef fill(&block) = block.binding.local_variable_set(:parcel, 1)") },
  "eval" => { HEAD => "eval(\"parcel = 1\")\n    #{HEAD}" }, "instance_eval" => { HEAD => "instance_eval(\"1\")\n    #{HEAD}" },
  "a second def" => { REFUSE => "#{REFUSE}\n  def refuse(parcel) = log\n" }, "a second def ahead" => { REFUSE => "  def refuse(parcel) = log\n\n#{REFUSE}" },
  "conditional second def" => { REFUSE => "#{REFUSE}\n  if ENV[\"PATH\"]\n    def refuse(parcel) = log\n  end\n" },
  "an alias over it" => { REFUSE => "#{REFUSE}\n  def soft(parcel) = log\n  alias refuse soft\n" }, "alias_method over it" => { REFUSE => "#{REFUSE}\n  def soft(parcel) = log\n  alias_method :refuse, :soft\n" },
  "define_method over it" => { REFUSE => "#{REFUSE}\n  define_method(:refuse) { |parcel| log }\n" }, "define_method by a name" => { REFUSE => "#{REFUSE}\n  define_method([\"re\", \"fuse\"].join) { |parcel| log }\n" },
  "a module put ahead" => { REFUSE => "#{REFUSE}\n  prepend(Module.new { def refuse(parcel) = log })\n" }, "a named module put ahead" => { "class ParcelsController" => "module Soft\n  def refuse(parcel) = log\nend\n\nclass ParcelsController", REFUSE => "#{REFUSE}\n  prepend Soft\n" },
  "one object's own" => { CALL => "extend(Module.new { def refuse(parcel) = log })\n    refuse(@parcel)\n" }, "one object's own def" => { CALL => "def self.refuse(parcel) = log\n    refuse(@parcel)\n" },
  "undef" => { REFUSE => "#{REFUSE}\n  def method_missing(*) = log\n  undef refuse\n" },
  "under if" => call("refuse(@parcel) if params[:x]"), "under unless" => call("refuse(@parcel) unless @parcel.nil?"), "after and" => call("params[:x] && refuse(@parcel)"), "after or" => call("log || refuse(@parcel)"),
  "in a block" => call("[].each { refuse(@parcel) }"), "in a lambda" => call("later = -> { refuse(@parcel) }"), "in a case" => call("case params[:x]\n    when 1 then refuse(@parcel)\n    end"),
  "in an ensure" => call("begin\n      return if params[:x].nil?\n    ensure\n      refuse(1)\n    end"), "with a splat" => { **refuse("def refuse(first, parcel)\n  #{HEAD}\nend"), **call("refuse(*[1, 1], @parcel) rescue nil") },
  "another object" => { **call("Parcel.refuse(@parcel)") }, "by send" => call("send(:refuse, 1)"), "a written argument" => call("refuse(@parcel || 1)"), "its value asked" => call("refuse(@parcel.to_s)"),
  "false kept" => { HEAD => "head(:not_found) if parcel.nil?", CALL => "@parcel = false if params[:x]\n    refuse(@parcel)\n" },
  "safe nil?" => { HEAD => "head(:not_found) if parcel&.nil?" }, "safe !" => { HEAD => "head(:not_found) if parcel&.!" }, "safe ! and an else" => { HEAD => "return if !(parcel&.!)\n    head(:not_found)" },
  "safe ! then return" => { HEAD => "return unless parcel&.!\n    head(:not_found)" }, "safe call that clears" => { HEAD => "head(:not_found) unless parcel&.then { @parcel = nil\n 1 }", CALL => "@parcel = 1\n    refuse(@parcel)\n" },
  "safe call with a clearing argument" => { **refuse("def refuse(parcel)\n  head(:not_found) unless parcel&.equal?(forget || parcel)\nend\n\ndef forget = (@parcel = nil)"), CALL => "@parcel = 1\n    refuse(@parcel)\n" },
  "two safe calls" => { HEAD => "head(:not_found) unless parcel&.label&.nil?" }, "or of two" => { HEAD => "head(:not_found) unless parcel || params[:x]" }, "and of a no" => { HEAD => "head(:not_found) if parcel.nil? && params[:x]" },
  "a test by super" => { HEAD => "super rescue log" }, "a ternary the wrong way" => { HEAD => "parcel ? head(:not_found) : log" },
  "goes round and round" => { HEAD => "params[:y] ? refuse(parcel) : log" }, "recursion with a write" => refuse("def refuse(parcel)\n  refuse2(parcel)\nend\n\ndef refuse2(given)\n  refuse3(1)\nend\n\ndef refuse3(parcel)\n  head(:not_found) unless parcel\nend"),
  "public and an action" => { "  private\n" => "" }
}.freeze

Halt = Class.new(StandardError)
CONTROLLER = <<~RUBY
  class ApplicationController
    def self.before_action(name, **) = (@before ||= []) << name
    def self.before = @before
    attr_reader :seen
    def initialize(given) = (@given = given; @seen = [])
    def params = @given
    def performed? = @done
    def head(*) = (@done = true)
    alias render head
    alias redirect_to head
    def log = nil
    def saw(value) = @seen << value
  end
  class Parcel
    def self.find_by(**) = nil
    def self.refuse(*) = nil
  end
RUBY

# Whether nil reaches the action on one of a few requests.
def nil_there?(text)
  [Hash.new(nil), { code: 1, x: 1 }, { x: 1 }].any? do |given|
    room = Module.new
    room.module_eval(CONTROLLER)
    room.module_eval(text)
    klass = room.const_get(:ParcelsController)
    object = klass.new(given)
    begin
      klass.before.each { |name| object.performed? or object.send(name) }
      object.show unless object.performed?
    rescue StandardError, SystemStackError
      nil
    end
    object.seen.include?(nil)
  end
end

def noted?(text)
  lines = text.lines
  callback = Sigfactory::Facts::ActionCallback.new(method: "find_parcel", only: %w[show], except: [], conditional: false)
  defined = %w[show find_parcel refuse].to_h { |name| [name, Sigfactory::Facts::Place.new(path: "parcels.rb", line: (lines.rindex { _1.include?("def #{name}") } || 0) + 1)] }
  controller = Sigfactory::Facts::Controller.new(name: "::ParcelsController", actions: %w[show], callbacks: [callback], defined:)
  Sigfactory::Guarded.notes({ "parcels.rb" => text }, [controller], [["::ParcelsController", "@parcel", "::Parcel | nil"]]).any? { lines.fetch(_1.line - 1).include?("def show") }
end

FORMS.each do |name, change|
  text = change.reduce(BASE) { |at, (from, to)| at.include?(from) ? at.sub(from) { to } : abort("#{name}: no #{from.inspect}") }
  noted = noted?(text)
  reached = nil_there?(text)
  puts "#{noted && reached ? "WRONG" : noted ? "taken" : reached ? "refused" : "refused, nil never there"}  #{name}"
end
