# frozen_string_literal: true

# Run bin/probe with SIGFACTORY_IVAR_MEMO set to 0 and then 1 via --env.
CASES = [
  ["plain", 'class Q; def get = (@x ||= 1); end', 'Q.new.get'],
  ["sibling", 'class Q; def get = "s"; def other = (@x ||= 1); end', 'Q.new.get'],
  ["different slots", 'class Q; def get = (@x ||= "s"); def other = (@y ||= 1); end', 'Q.new.get'],
  ["inner write", 'class Q; def get = (@x ||= (@x = "s"; 1)); end', 'Q.new.get'],
  ["inner false", 'class Q; def get = (@x ||= (@x = 1; false)); end', 'Q.new.get'],
  ["override", 'class Q; def val = 1; def get = (@x ||= val); end; class R < Q; def val = "s"; end', 'R.new.get'],
  ["early return", 'class Q; def get; 1.times { return "s" }; @x ||= 1; end; end', 'Q.new.get'],
  ["falsy old", 'class Q; def initialize = (@x = false); def get = (((@x ||= nil))); end', 'Q.new.get']
].map { |a| a + ["Q#get"] }
