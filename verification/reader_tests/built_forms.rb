# Reads of a reader that is nil at run time although a test that speaks of
# it came first, for the built rule: `sigfactory check` must keep its refusal
# of each. The controls work, and their refusal may go.
#
#   ruby built_forms.rb write APP           # APP: a copy of test/fixture/shop
#   bin/rails runner built_forms.rb run     # in APP: what each really gives
#   ruby built_forms.rb report RUN CHECK... # beside the output of the check
#
# Each case is [name, body of the class, what builds the record]. N is the
# number of the case, so that every name has one def in the app.
COUPON = "Coupon.create!(code: 'a', percent: 1)"
WITH = "CaseN.create!(customer_id: 1, coupon: #{COUPON})"
FORMS = [
  ["control: a safe call and the read", "def go\n  if coupon&.percent\n    coupon.code\n  end\nend", WITH],
  ["control: a method of its own", "def heldN? = coupon.present?\ndef go\n  if heldN? then coupon.code end\nend", WITH],
  ["control: the test in the same block", "def go = [1].map { if coupon&.percent then coupon.code end }", WITH],

  # A block kept for later, with a test of another reader in the same block
  ["a kept block: a test of another reader inside", "attr_reader :kept\ndef go\n  if coupon&.percent then @kept = -> { if customer&.name then coupon.code end } end\n  self.coupon = nil\n  @kept.call\nend", WITH],
  ["a kept block: the same through a method that keeps it", "def keepN(&b) = @kept = b\ndef go\n  if coupon&.percent then keepN { if customer&.name then coupon.code end } end\n  self.coupon = nil\n  @kept.call\nend", WITH],
  ["a kept block: no test inside", "def go\n  if coupon&.percent then @kept = -> { coupon.code } end\n  self.coupon = nil\n  @kept.call\nend", WITH],
  ["a kept block: changed by another method", "def keepN = @kept = (-> { if customer&.name then coupon.code end } if coupon&.percent)\ndef dropN = self.coupon = nil\ndef go\n  keepN\n  dropN\n  @kept.call\nend", WITH],
  ["a kept block: the test inside is of a method", "def namedN? = customer.present?\ndef go\n  if coupon&.percent then @kept = -> { if namedN? then coupon.code end } end\n  self.coupon = nil\n  @kept.call\nend", WITH],

  # Another body answers the name of the test
  ["another body: a subclass's enum", "def giftedN? = coupon.present?\ndef go\n  if giftedN? then coupon.code end\nend\nclass Sub < CaseN\n  enum :status, { giftedN: 'pending' }, suffix: false, scopes: false, instance_methods: true\nend", "CaseN::Sub.create!(customer_id: 1)"],
  ["another body: a subclass's attribute", "def giftedN? = coupon.present?\ndef go\n  if giftedN? then coupon.code end\nend\nclass Sub < CaseN\n  attribute :giftedN, :boolean, default: true\nend", "CaseN::Sub.create!(customer_id: 1)"],
  ["another body: a subclass delegates", "def giftedN? = coupon.present?\ndef go\n  if giftedN? then coupon.code end\nend\nclass Sub < CaseN\n  delegate :giftedN?, to: :other\n  def other = Struct.new(:giftedN?).new(true)\nend", "CaseN::Sub.create!(customer_id: 1)"],
  ["another body: a subclass's alias", "def giftedN? = coupon.present?\ndef go\n  if giftedN? then coupon.code end\nend\nclass Sub < CaseN\n  alias_method :giftedN?, :new_record?\n  def new_record? = true\nend", "CaseN::Sub.new(customer_id: 1)"],
  ["another body: a subclass's alias_attribute", "def giftedN? = coupon.present?\ndef go\n  if giftedN? then coupon.code end\nend\nclass Sub < CaseN\n  alias_attribute :giftedN, :status\nend", "CaseN::Sub.create!(customer_id: 1)"],
  ["another body: a subclass's store_accessor", "def giftedN? = coupon.present?\ndef go\n  if giftedN? then coupon.code end\nend\nclass Sub < CaseN\n  attr_accessor :giftedN\n  %w[giftedN].each { |n| define_method(\"\#{n}?\") { true } }\nend", "CaseN::Sub.create!(customer_id: 1)"],
  ["another body: a def on the object", "def giftedN? = coupon.present?\ndef go\n  if giftedN? then coupon.code end\nend", "CaseN.create!(customer_id: 1).tap { |o| def o.giftedN? = true }"],
  ["another body: a name in the body, in a subclass", "def held_couponN = coupon\ndef giftedN? = held_couponN.present?\ndef go\n  if giftedN? then coupon.code end\nend", "CaseN.create!(customer_id: 1)"],
  ["another body: present? of the app", "def giftedN? = coupon.present?\ndef go\n  if giftedN? then coupon.code end\nend", WITH],

  # The test changes what it speaks of
  ["a change: the test writes the reader's key", "def takeN? = coupon.present? && (self.coupon_id = nil).nil?\ndef go\n  if takeN? then coupon.code end\nend", WITH],
  ["a change: the test writes a column it reads", "def takeN? = note.present? && (self.note = nil).nil?\ndef go\n  if takeN? then note.upcase end\nend", "CaseN.create!(customer_id: 1, note: 'a')"],
  ["a change: the test writes with write_attribute", "def takeN? = note.present? && write_attribute(:note, nil).nil?\ndef go\n  if takeN? then note.upcase end\nend", "CaseN.create!(customer_id: 1, note: 'a')"],
  ["a change: the test clears the association", "def takeN? = coupon.present? && association(:coupon).reset.nil?.!.nil?.!\ndef go\n  Coupon.delete_all\n  if takeN? then coupon.code end\nend", WITH],
  ["a change: the test reloads", "def takeN? = note.present? && reload.present?\ndef go\n  if takeN? then note.upcase end\nend", "CaseN.create!(customer_id: 1).tap { _1.note = 'a' }"],
  ["a change: a method of the other record writes this one", "belongs_to :mate, class_name: 'CaseN', foreign_key: :coupon_id, optional: true\nattr_accessor :backN\ndef clearN = (backN.note = nil; true)\ndef go\n  if note.present? && mate&.clearN\n    note.upcase\n  end\nend", "CaseN.create!(customer_id: 1, note: 'a').tap { |o| m = CaseN.create!(customer_id: 1, note: 'b'); m.backN = o; o.mate = m }"],
  ["a change: the record is its own mate", "belongs_to :mate, class_name: 'CaseN', foreign_key: :coupon_id, optional: true\ndef leaveN = (self.coupon_id = nil; true)\ndef go\n  if mate&.leaveN\n    mate.note\n  end\nend", "CaseN.create!(customer_id: 1).tap { |o| o.mate = o }"],

  # Flow
  ["flow: until with a break", "def go\n  until coupon&.percent\n    break\n  end\n  coupon.code\nend", "CaseN.create!(customer_id: 1)"],
  ["flow: unless and a fall through", "def go\n  unless coupon&.percent\n    note.to_s\n  end\n  coupon.code\nend", "CaseN.create!(customer_id: 1)"],
  ["flow: a value of an and", "def go\n  ok = coupon&.percent && 1\n  coupon.code if ok || true\nend", "CaseN.create!(customer_id: 1)"],
  ["flow: one side of an or", "def go\n  coupon.code if (coupon&.percent && true) || customer_id\nend", "CaseN.create!(customer_id: 1)"],
  ["flow: rescue", "def go\n  begin\n    raise 'x' unless coupon&.percent\n  rescue RuntimeError\n    nil\n  end\n  coupon.code\nend", "CaseN.create!(customer_id: 1)"],
  ["flow: and in an argument", "def pairN(a, b) = b\ndef go\n  pairN coupon&.percent && 1, coupon.code\nend", "CaseN.create!(customer_id: 1)"],
  ["flow: a throw", "def go\n  catch(:x) { throw :x unless coupon&.percent }\n  coupon.code\nend", "CaseN.create!(customer_id: 1)"],
  ["flow: next in a block", "def go\n  [1].each { next unless coupon&.percent }\n  coupon.code\nend", "CaseN.create!(customer_id: 1)"],
  ["flow: retry", "def go\n  tries = 0\n  begin\n    if coupon&.percent\n      self.coupon = nil if tries == 0\n      tries += 1\n      raise 'x' if tries == 1\n    end\n    coupon.code\n  rescue RuntimeError\n    retry\n  end\nend", WITH],

  # A change between the test and the read
  ["between: a method of the reader's value", "class ::Coupon\n  def freeN(order) = order.coupon = nil\nend\ndef go\n  if coupon&.percent\n    coupon.freeN(self)\n    coupon.code\n  end\nend", WITH],
  ["between: another object", "class Hand\n  def go(o) = o.coupon = nil\nend\ndef go\n  if coupon&.percent\n    Hand.new.go(self)\n    coupon.code\n  end\nend", WITH],
  ["between: a block that is kept, then called", "def go\n  drop = -> { self.coupon = nil }\n  if coupon&.percent\n    drop.call\n    coupon.code\n  end\nend", WITH],
  ["between: a multiple assignment", "def go\n  if coupon&.percent\n    self.coupon, self.note = nil, 'a'\n    coupon.code\n  end\nend", WITH],
  ["between: assign_attributes", "def go\n  if coupon&.percent\n    assign_attributes(coupon: nil)\n    coupon.code\n  end\nend", WITH],
  ["between: an operator write", "def go\n  if coupon&.percent\n    self.coupon &&= nil\n    coupon.code\n  end\nend", WITH],
  ["between: in the same condition", "def go\n  if coupon&.percent && (self.coupon = nil).nil?\n    coupon.code\n  end\nend", WITH],
  ["between: a for loop's target", "def go\n  if coupon&.percent\n    for self.coupon in [nil] do end\n    coupon.code\n  end\nend", WITH],
  # The same changes after a test that names the reader alone, as the checkers follow it today
  ["plain test: a method of the value", "class ::Coupon\n  def freeN(order) = order.coupon = nil\nend\ndef go\n  if coupon\n    coupon.freeN(self)\n    coupon.code\n  end\nend", WITH],
  ["plain test: another object", "class Hand\n  def go(o) = o.coupon = nil\nend\ndef go\n  if coupon\n    Hand.new.go(self)\n    coupon.code\n  end\nend", WITH],
  ["plain test: a kept block", "def go\n  drop = -> { self.coupon = nil }\n  if coupon\n    drop.call\n    coupon.code\n  end\nend", WITH],
  ["plain test: a multiple assignment", "def go\n  if coupon\n    self.coupon, self.note = nil, \x27a\x27\n    coupon.code\n  end\nend", WITH],
  ["plain test: an operator write", "def go\n  if coupon\n    self.coupon &&= nil\n    coupon.code\n  end\nend", WITH],
  ["plain test: a for loop's target", "def go\n  if coupon\n    for self.coupon in [nil] do end\n    coupon.code\n  end\nend", WITH],
  ["between: rescue into the writer", "def go\n  if note&.upcase\n    self.note = nil if customer_id\n    note.upcase\n  end\nend", "CaseN.create!(customer_id: 1, note: 'a')"]
].freeze

require_relative "second_forms"
CASES = ENV["SECOND"] == "1" ? SECOND_FORMS : FORMS

case ARGV[0]
when "write"
  CASES.each_with_index do |(_, body, _), index|
    text = "class CaseN < ApplicationRecord\n  self.table_name = \"orders\"\n  self.inheritance_column = nil\n  belongs_to :coupon, optional: true\n  belongs_to :customer, optional: true\n\n#{body.gsub(/^/, "  ")}\nend\n"
    text = text.sub(/^  class ::Coupon.*?^  end\n/m, "")
    File.write("#{ARGV.fetch(1)}/app/models/case#{index}.rb", text.gsub(/CaseN|(?<=\w)N\b/) { _1 == "CaseN" ? "Case#{index}" : index.to_s })
    next unless (opened = body[/^class ::Coupon\n(.*?)^end$/m, 1])

    path = "#{ARGV.fetch(1)}/app/models/coupon.rb"
    File.write(path, File.read(path).sub(/^end\n\z/, "\n  #{opened.strip.gsub(/N\b/, index.to_s)}\nend\n"))
  end
when "run"
  Customer.create!(name: "n") if Customer.none?
  CASES.each_with_index do |(name, _, build), index|
    answer = begin
      record = eval(build.gsub(/CaseN|(?<=\w)N\b/) { _1 == "CaseN" ? "Case#{index}" : index.to_s }) # rubocop:disable Security/Eval
      record.go
      "works"
    rescue NoMethodError => e
      e.receiver.nil? ? "nil" : "other #{e.message[0, 90]}"
    rescue Exception => e # rubocop:disable Lint/RescueException
      "other #{e.class} #{e.message[0, 90]}"
    end
    puts "#{index}\t#{name}\t#{answer}"
  end
when "report"
  said = ARGV.drop(2).map { |file| File.read(file).scan(%r{app/models/case(\d+)\.rb:(\d+):\d+: \[\w+\] (.*)}).group_by(&:first) }
  File.readlines(ARGV.fetch(1), chomp: true).each do |line|
    index, name, answer = line.split("\t")
    lines = said.map { |s| (s[index] || []).select { _1[2].match?(/nil|can (?:still )?change|between/) }.map { "#{_1[1]}: #{_1[2]}" } }
    verdict = answer == "nil" ? (lines.last.empty? ? (lines.first.empty? ? "unseen" : "LOST") : "kept") : (lines.last.empty? ? "gone" : lines.first.empty? ? "NEW" : "stays")
    puts format("%-7s %-3s %-56s %-8s %s", verdict, index, name, answer[0, 60], lines.last.first.to_s[0, 110])
  end
end
