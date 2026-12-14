# frozen_string_literal: true

module DurableRubyCodeEdit
  # Turns an ERB template into Ruby that Prism can parse, keeping every byte
  # offset. Template text becomes spaces (newlines stay), tag delimiters become
  # spaces, and each closing +%>+ becomes +;+, so an offset into the Ruby is the
  # same offset into the template and fixes apply to the template directly.
  module Erb
    module_function

    # @param template [String]
    # @return [String] Ruby source with the same byte length as +template+
    def to_ruby(template)
      src = template.b
      out = src.gsub(/[^\n]/n, " ")
      pos = 0
      while (open = src.index("<%", pos))
        marker = src.byteslice(open + 2, 1)
        if marker == "%"
          pos = open + 3
          next
        end

        close = src.index("%>", open + 2)
        break unless close

        unless marker == "#"
          code_start = open + 2
          code_start += 1 if ["=", "-"].include?(marker)
          code_start += 1 if marker == "=" && src.byteslice(code_start, 1) == "="
          code_end = close
          code_end -= 1 if close > code_start && src.byteslice(close - 1, 1) == "-"
          out[code_start...code_end] = src.byteslice(code_start...code_end)
          out[close] = ";"
        end
        pos = close + 2
      end
      out.force_encoding(template.encoding)
    end
  end
end
