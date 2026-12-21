# frozen_string_literal: true

require "active_record"
require_relative "selector_replay"

class RenderTag < ActiveRecord::Base
end

class RenderRecord < ActiveRecord::Base
  has_one :tag_title, class_name: "RenderTag"

  def title = :original
  def read(name)
    public_send(name) if self.class.reflect_on_association("tag_#{name}")&.klass == RenderTag
  end
end

class ChangedRecord < RenderRecord
  prepend Module.new { def title = :replacement }
end

class WrappedRecord < RenderRecord
  def public_send(*) = :wrapped
end

class ExtendedRecord < RenderRecord
  has_one :tag_extra, class_name: "RenderTag"
  def extra = :additional
end

def snapshot(klass, name, pin)
  actual = klass.instance_method(name)
  raise unless klass.public_method_defined?(name)
  actual == pin ? "[some (.body 1)]" : "[some (.body 2)]"
end

lines = ["import RenderReflection", "open Sigfactory.RenderReflection"]
checks = { RenderRecord => :original, ChangedRecord => :replacement, WrappedRecord => :wrapped,
           ExtendedRecord => :additional }
checks.each do |klass, expected|
  names = klass.reflect_on_all_associations.filter_map do |r|
    r.name.to_s.delete_prefix("tag_") if r.name.to_s.start_with?("tag_") && r.klass == RenderTag
  end
  raise unless names.all? { |n| /\A[a-z]+\z/.match?(n) }
  value = klass.allocate.read(klass == ExtendedRecord ? "extra" : "title")
  raise unless value == expected
  send = snapshot(klass, :public_send, Kernel.instance_method(:public_send))
  title = snapshot(klass, :title, RenderRecord.instance_method(:title))
  target = '(fun n => if n == "title" then ' + title + ' else [none])'
  lines << "example : accepts 1 #{send} #{names.inspect} #{target} [1] = #{value == :original} := by decide"
end
raise unless RenderRecord.allocate.read("absent").nil?
SelectorReplay.verify(lines)
puts "four reflection snapshots and absent guard checked"
