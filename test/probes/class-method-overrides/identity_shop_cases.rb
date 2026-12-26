# frozen_string_literal: true

# Reading classes, their parents and their mixins must not dispatch to
# comparison and reflection methods supplied by the application.
forms = ["equal? = true", "equal?(other) = false", "equal?(other) = true", "equal?(*) = raise",
         "==(*) = raise", "name(*) = raise", "instance_method(*) = raise", "ancestors(*) = raise"]
files = { "app/models/marker.rb" => "class Marker; def self.equal? = true; def tag = 1; end" }
rows = [["marker", nil, "1", "Marker#tag"]]
forms.each_with_index do |form, i|
  files["app/models/stamp#{i}.rb"] = "class Stamp#{i}; def self.#{form}; def tag = 1; end"
  files["app/models/child#{i}.rb"] = "class Child#{i} < Stamp#{i}; def mark = 2; end"
  files["app/models/badge#{i}.rb"] = "module Badge#{i}; def self.#{form}; def number = 3; end"
  files["app/models/card#{i}.rb"] = "class Card#{i}; include Badge#{i}; def label = 4; end"
  rows << ["class #{form}", nil, "1", "Stamp#{i}#tag"]
  rows << ["parent #{form}", nil, "2", "Child#{i}#mark"]
  rows << ["module #{form}", nil, "3", "Badge#{i}#number"]
  rows << ["include #{form}", nil, "4", "Card#{i}#label"]
end
files["app/models/plain_mark.rb"] = "class PlainMark; def tag = 1; end"
SHOP = { "write" => files }.freeze
CASES = rows + [["plain", nil, "1", "PlainMark#tag"]]
