"""Build the static bilingual LED text atlas; font files are read, not bundled."""
from pathlib import Path
import argparse
from PIL import Image, ImageDraw, ImageFont

MESSAGES = [
    ("计算机科学与技术学院欢迎您！",
     "Welcome to School of Computer Science and Technology"),
    ("为天下储人才  为国家图富强",
     "Reserve Talents for the World, Seek Prosperity for the Nation"),
    ("学无止境  气有浩然",
     "Noble in Spirit, Endless in Knowledge"),
]

def main():
    parser = argparse.ArgumentParser()
    parser.add_argument("--chinese-font", default="C:/Windows/Fonts/simkai.ttf")
    parser.add_argument("--english-font", default="C:/Windows/Fonts/times.ttf")
    args = parser.parse_args()
    width, height = 3072, 330
    atlas = Image.new("RGB", (width, height * len(MESSAGES)), "black")
    draw = ImageDraw.Draw(atlas)
    for index, (chinese, english) in enumerate(MESSAGES):
        for text, path, size, center_y in [
            (chinese, args.chinese_font, 160, 98),
            (english, args.english_font, 100, 250),
        ]:
            while True:
                font = ImageFont.truetype(path, size)
                bounds = draw.textbbox((0, 0), text, font=font)
                if bounds[2] - bounds[0] <= width - 90:
                    break
                size -= 1
            x = (width - bounds[2] + bounds[0]) / 2 - bounds[0]
            y = index * height + center_y - (bounds[3] - bounds[1]) / 2 - bounds[1]
            draw.text((x, y), text, fill="white", font=font)
    target = Path(__file__).resolve().parents[1] / "assets/hall_led/slogans_atlas.png"
    target.parent.mkdir(parents=True, exist_ok=True)
    atlas.save(target, optimize=True)
    print(target)

if __name__ == "__main__":
    main()
