# frozen_string_literal: true

require_relative "../../../../lib/sigfactory/contracts"

module Chain
  # First gate only. A standing body is not a fitted, publishable signature.
  class BundledBodies
    Body = Data.define(:gem,:version,:path,:key,:digest,:state,:detail)

    def self.load(project)
      rows = Dir.glob(File.join(project,".sigfactory/facts/*.json")).sort.flat_map do |path|
        lib = JSON.parse(File.read(path))
        lib.fetch("bodies",[]).map do |row|
          Body.new(lib.fetch("gem"),lib.fetch("version"),*row.values_at("path","key","digest","state","detail"))
        end
      end
      new(Sigfactory::Contracts.shipped,rows)
    end

    def initialize(contracts,rows)
      unique = rows.uniq.group_by { |r| [r.gem,r.path,r.key] }.values.select(&:one?).flatten
      @index = {}
      Sigfactory::Contracts.standing(contracts,unique).each do |standing|
        standing.contract.typed.each do |member|
          [member.owner,member.answered_by].compact.uniq.each do |owner|
            (@index[[owner,member.name]] ||= []) << [standing,member]
          end
        end
      end
    end

    def status(token)
      (raw,eigen,name), = JSON.parse(token.delete_prefix("external:"))
      owner = raw.delete_prefix("::") + (eigen ? "::<<self" : "")
      candidates = @index[[owner,name]] or return
      held = candidates.select { |s,_| s.stands? && !s.contract.premises.empty? }
      return :broken if held.empty?
      return :indirect unless held.any? { |_,m| m.owner == owner && !m.answered_by }
      :direct
    end

    def classify(extra)
      extra.grep(/^external:/).to_h { |key| [key,status(key)] }.compact
    end
  end
end
