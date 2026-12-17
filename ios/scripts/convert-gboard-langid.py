#!/usr/bin/env python3
"""Export the verified Gboard language-ID graph's constants (pip install tflite)."""

import argparse
import hashlib
from pathlib import Path
import struct

import tflite


def convert(source, destination):
    data = source.read_bytes()
    if hashlib.sha256(data).hexdigest() != "e4f6547fab994f7bfec1ca4145ae889c182aaed8c614e4debf96f5ff9fab3602":
        raise ValueError("expected the verified 235,816-byte Gboard language-ID model")
    model = tflite.Model.GetRootAsModel(data)
    graph = model.Subgraphs(0)

    def raw(index):
        return bytes(model.Buffers(graph.Tensors(index).Buffer()).DataAsNumpy())

    def quantization(index):
        quant = graph.Tensors(index).Quantization()
        return struct.pack("<fi", quant.Scale(0), quant.ZeroPoint(0))

    def layer(index):
        op = graph.Operators(index)
        weight, bias = op.Inputs(1), op.Inputs(2)
        return quantization(weight) + quantization(op.Outputs(0)) + raw(weight) + raw(bias)

    out = b"GLI1" + quantization(48) + quantization(64)
    out += layer(1) + layer(3)
    for attention, values, pool in ((12, 13, 16), (18, 20, 23), (25, 27, 30), (32, 34, 37), (6, 8, 11)):
        out += layer(attention) + layer(values) + quantization(graph.Operators(pool).Outputs(0))
    out += layer(39)
    destination.write_bytes(out)
    print(f"{destination.name}: {len(out):,} bytes")


if __name__ == "__main__":
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument("source", type=Path)
    parser.add_argument("destination", type=Path)
    args = parser.parse_args()
    convert(args.source, args.destination)
