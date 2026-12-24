# frozen_string_literal: true

# Forms that need Rails: a copy of the shop holds this file as app/services/gb.rb. Gb.real gives what each method
# answers once the writer beside it has run.
module NowParts
  extend ActiveSupport::Concern

  def mark = self.how = "s"
end

class Now < ActiveSupport::CurrentAttributes
  attribute :who, :what, :where, :when, :how
  attribute :mode, default: "s"
  include NowParts
end

class Gb
  def all = [*Customer.all].first
  def who = Now.who
  def what = Now.what
  def where = Now.where
  def when = Now.when
  def how = Now.how
  def mode = Now.mode
  def opts = [{x: 1}].dup.then { |a| a.extract_options! }[:x]
  delegate :nil?, :kind, to: :part
  delegate :to_a, to: :part, prefix: false

  def part = (Now.who == :never) ? 1 : nil
  def hours = 1 + 1.hour
  def slow = 1.5 * 2.days
  def built = {}.tap { |h| h.merge!(a: 1) }[:a]

  def write_who
    Now.who = 1
    now = Now
    now.who = "s"
    who
  end

  def write_what
    Now.what = 1
    Now.set({what: "s"}) { what }
  end

  def write_where
    Now.where = 1
    values = {where: "s"}
    Now.set(**values) { where }
  end

  def write_when
    Now.when = 1
    Now.instance.when = "s"
    self.when
  end

  def write_how
    Now.how = 1
    Now.instance.mark
    how
  end

  def write_mode
    [mode, Now.mode = 1].first
  end

  def self.real
    q = new
    {all: (Customer.create!(name: "a") rescue Customer.new.save(validate: false)) && q.all, who: q.write_who, what: q.write_what, where: q.write_where,
     when: q.write_when, how: q.write_how, mode: q.write_mode, opts: q.opts, built: q.built,
     nil?: q.nil?, hours: q.hours, slow: q.slow}.transform_values { |v| ActiveSupport::Duration === v ? ActiveSupport::Duration : v.class }
  end
end
