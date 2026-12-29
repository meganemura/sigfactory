# frozen_string_literal: true

require_relative "reflected_columns"

module Chain
  # Conditional replay only. Supply the reader at an actual dispatch,
  # never as a blanket grant to every occurrence of a token.
  class ReflectedDispatch < NominalArguments
    attr_reader :reader_sites

    def readers(associations,columns)
      @readers = [associations,columns]
      @reader_sites = Hash.new { |h,k| h[k] = Set.new }
      @reader_cache = {}
    end

    def shared_result(owner,eigen,call)
      established = super
      return established if established
      return if eigen || call.arguments || call.block || call.attribute_write? || !@readers
      token = "external:" + JSON.generate([["::#{owner}",false,call.name.to_s],nil])
      unless @reader_cache.key?(token)
        @reader_cache[token] = @readers.lazy.map { |reader| reader.result(token) }.find(&:itself)
      end
      types = @reader_cache[token] or return
      @reader_sites[token] << call.location.start_offset
      @needs << :reflected_reader_contract
      types.to_set
    end
  end
end
