"""Targeted CPU-only tests: python -B tests/outline_uv_conversion.py."""
import sys
from pathlib import Path
import unittest

sys.path.insert(0, str(Path(__file__).resolve().parents[1] / 'tools'))
import remove_outline_uv as converter


class OutlineConversion(unittest.TestCase):
    def mesh(self):
        # Two triangles share positions but have independent UV seam vertices.
        return converter.read_lua(b'''-- Source: test.obj
-- GPU vertices: 6 | Triangles: 2
return {vertices={
{0,0,0,0,0,1},{1,0,0,0,0,1},{0,1,0,0,0,1},
{0,0,0,.25,.25,.75},{1,0,0,0.000001,0,1},{0,1,0,.25,.75,.5}},
indices={1,3,2,4,5,6}}''')

    def test_exact_signature_and_black_artwork(self):
        original = self.mesh()
        result, removed = converter.clean(original)
        self.assertEqual(removed, [0])
        self.assertEqual(result.vertices, original.vertices[3:])
        self.assertEqual(result.indices, [1,2,3])
        self.assertEqual(result.tokens, original.tokens[3:])
        self.assertEqual(converter.read_lua(converter.write_lua(result)).vertices, result.vertices)

    def test_mirror_winding_and_order(self):
        original = self.mesh()
        result, _ = converter.clean(original)
        self.assertEqual(list(converter.corners(original, True))[1:], list(converter.corners(result, True)))

    def test_unflipped_maya_signature_is_not_removed(self):
        mesh = self.mesh()
        mesh.vertices = [(*v[:3],0,1,v[5]) for v in mesh.vertices]
        result, removed = converter.clean(mesh)
        self.assertIs(result, mesh)
        self.assertEqual(removed, [])

    def test_explicit_artistic_preservation(self):
        original = self.mesh()
        result, removed = converter.clean(original, preserve=True)
        self.assertIs(result, original)
        self.assertEqual(removed, [])

    def test_empty_result_refused(self):
        mesh = self.mesh()
        mesh.indices = [1,2,3]
        with self.assertRaises(ValueError): converter.clean(mesh)

    def test_lua_expressions_and_invalid_indices_refused(self):
        with self.assertRaises(ValueError): converter.read_lua(b'return os.execute("bad")')
        mesh = self.mesh(); mesh.indices[0] = 999
        with self.assertRaises(ValueError): converter.validate(mesh)

    def test_pak_rebuild_metadata_fixed_attributes(self):
        original = self.mesh()
        original.vertices = [tuple(round(x*1000000) for x in v) for v in original.vertices]
        original.scale = 1000000
        h = converter.asset_hash('assets/test_idle.lua')
        result, _ = converter.clean(original)
        data = converter.write_pak([(h,result,None,0,0),(h+1,original,None,0,0)])
        entries = converter.read_pak(data)
        self.assertEqual(entries[0][1].vertices, result.vertices)
        self.assertEqual(entries[1][1].indices, original.indices)
        self.assertEqual(converter.write_pak(entries), data)
        broken = bytearray(data); broken[16+16] ^= 1
        with self.assertRaises(ValueError): converter.read_pak(bytes(broken))


if __name__ == '__main__': unittest.main()
