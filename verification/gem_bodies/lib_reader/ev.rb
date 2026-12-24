# frozen_string_literal: true

# The reader in lib/sigfactory/reading.rb of CHECKOUT under the interface that run.rb asks for. Set LOOKUP to
# lib/sigfactory/booted/lookup.rb of the same checkout. A definition that the text runs later is found by Redefined,
# as Workspace does it.
$:.unshift File.join(ENV.fetch("CHECKOUT"), "lib")
require "sigfactory/reading"
require "sigfactory/workspace"
class Ev
  attr_accessor :files, :appfiles, :templates, :seen, :trace
  def initialize(snap, sigs) = (@snap = snap; @sigs = sigs)
  def reader
    @reader ||= begin
      l = RBS::EnvironmentLoader.new
      %w[json forwardable].each { l.add(library: _1, version: nil) rescue nil }
      @sigs.each { l.add(path: Pathname(_1)) if Dir.exist?(_1) }
      env = RBS::Environment.from_loader(l).resolve_type_names
      own = @files.map { File.realpath(_1) }
      Sigfactory::Reading.open(@snap, own: own).reader(env, signatures: File.realpath(File.dirname(@snap)) + "/sig") { |e| late(e) }
    end
  end
  def late(e)
    @late ||= Sigfactory::Redefined.definitions(@files.to_h { [_1, File.read(_1)] }).reject(&:settled)
    @late.any? { Sigfactory::Reading.answers?(_1, e, reader.classes) }
  end
  def show(v)
    return "untyped (#{v.why})" if v.is_a?(Sigfactory::Reading::Unknown)
    reader.signed.written(v) || "untyped (#{v.map(&:name)})"
  end
  def ptypes(*) = {}
  def place(c, s, m, _p) = reader.result(c, s, m)
  def ivplace(c, n) = reader.variable(c, n)
end
