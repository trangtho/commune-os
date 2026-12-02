# SPDX-FileCopyrightText: 2026 CommuneOS Contributors
# SPDX-License-Identifier: Apache-2.0
import unittest
from importlib.util import spec_from_file_location, module_from_spec
from pathlib import Path

spec = spec_from_file_location('check_images', Path(__file__).with_name('check-images.py'))
mod = module_from_spec(spec)
spec.loader.exec_module(mod)


class ImagePlatformTest(unittest.TestCase):
    def test_index(self):
        manifest = {'manifests': [
            {'platform': {'os': 'linux', 'architecture': 'amd64'}},
            {'platform': {'os': 'linux', 'architecture': 'arm64', 'variant': 'v8'}},
            {'platform': {'os': 'unknown', 'architecture': 'unknown'}},
        ]}
        self.assertTrue({'linux/amd64', 'linux/arm64'} <= mod.platforms(manifest))

    def test_single_image(self):
        self.assertEqual(mod.platforms({}, {'os': 'linux', 'architecture': 'amd64'}), {'linux/amd64'})
        self.assertEqual(mod.platforms({}), set())
