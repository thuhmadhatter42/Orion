import sys
import types


class ControlSurface(object):
    def update_display(self):
        pass


def port(direction):
    return lambda props=(): {"direction": direction, "props": list(props)}


def fake_framework():
    framework, caps = types.ModuleType("_Framework"), types.ModuleType("_Framework.Capabilities")
    caps.__dict__.update(CONTROLLER_ID_KEY="controller_id", PORTS_KEY="ports", AUTO_LOAD_KEY="auto_load",
                         NOTES_CC="notes_cc", SCRIPT="script", inport=port("in"), outport=port("out"),
                         controller_id=lambda vendor_id, product_ids, model_name: {
                             "vendor_id": vendor_id, "product_ids": product_ids, "model_names": [model_name]})
    framework.Capabilities = caps
    surface = types.ModuleType("_Framework.ControlSurface")
    surface.ControlSurface = ControlSurface
    sys.modules["_Framework.ControlSurface"] = surface
    sys.modules["_Framework"], sys.modules["_Framework.Capabilities"] = framework, caps


def fake_live(note):
    live, clip = types.ModuleType("Live"), types.ModuleType("Live.Clip")
    live.Clip, clip.MidiNoteSpecification = clip, note
    sys.modules["Live"], sys.modules["Live.Clip"] = live, clip


def load(path):
    fake_framework()
    module = types.ModuleType("BeatKeyAbleton")
    with open(path, "rb") as f:
        source = f.read()
    source.decode("ascii")
    exec(compile(source, path, "exec"), module.__dict__)
    return module
