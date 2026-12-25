# frozen_string_literal: true

# A value made of an `and` around an `or` and an `or` around that, each called with true and with false.
src = "class Src\n  def self.word = 'w'.dup\n  def self.maybe(flag) = flag ? 'm'.dup : nil\n  def self.num(flag) = flag ? 'm'.size : nil\n  def self.yes?(list) = list.empty?\nend\n"
one = ->(body) { "#{src}class Q\n  def got(flag) = #{body}\nend\nclass Go\n  def go = Q.new.got(true)\nend\n" }
v = ->(name, body) { [[name + " t", one.(body), "Q.new.got(true)", "Q#got"], [name + " f", one.(body), "Q.new.got(false)", "Q#got"]] }
CASES = [
 v.("1 safe && word", "(Src.maybe(flag)&.size && Src.word) || false"),
 v.("2 safe && (word || bool)", "(Src.maybe(flag)&.size && (Src.word || [1].empty?)) || false"),
 v.("3 num && (word || bool)", "(Src.num(flag) && (Src.word || [1].empty?)) || false"),
 v.("4 and or", "(Src.maybe(flag) and (Src.word or [1].empty?)) || false"),
 v.("5 num && (word || own bool)", "(Src.num(flag) && (Src.word || Src.yes?([1]))) || false"),
 v.("6 num && (word || word)", "(Src.num(flag) && (Src.word || Src.word)) || false"),
 v.("7 num && (maybe || word)", "(Src.num(flag) && (Src.maybe(!flag) || Src.word)) || false"),
 v.("8 safe && (maybe || word)", "(Src.maybe(flag)&.size && (Src.maybe(!flag) || Src.word)) || false"),
 v.("9 safe && (word || bool) || nil", "(Src.maybe(flag)&.size && (Src.word || [1].empty?)) || nil"),
 v.("10 safe && (word || bool) || :k", "(Src.maybe(flag)&.size && (Src.word || [1].empty?)) || :k"),
 v.("11 safe && (word || bool)", "(Src.maybe(flag)&.size && (Src.word || [1].empty?))"),
 v.("12 bool && (word || bool) || :k", "(Src.yes?(flag ? [] : [1]) && (Src.word || [1].empty?)) || :k"),
 v.("13 bool && (word || word)", "(Src.yes?(flag ? [] : [1]) && (Src.word || Src.word))"),
].flatten(1)
