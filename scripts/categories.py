"""Shared category definitions for the content pipeline.

Each category has:
  curated  - True when the pictures are hand-picked by their own script
  queries  - search terms sent to the Met search endpoint
  tags     - Met subject tags; an object must carry at least one to be accepted
  ko / en  - display names used by the app
"""

# Subjects that push a picture out of a category even when the category tag is present
# (a Nativity with an ox is not an "animals" painting).
RELIGIOUS = {"Madonna and Child", "Virgin Mary", "Christ", "Saints", "Angels", "Nativity",
             "Holy Family", "Adoration of the Magi", "Annunciation", "Crucifixion", "Putti"}
FIGURES = RELIGIOUS | {"Portraits", "Self-portraits", "Men", "Women", "Girls", "Boys", "Children", "Infants"}

CATEGORIES = {
    "portrait": {
        "ko": "초상화", "en": "Portraits",
        "queries": ["portrait"],
        "tags": {"Portraits", "Self-portraits"},
    },
    "landscape": {
        "ko": "풍경", "en": "Landscapes",
        "queries": ["landscape"],
        "tags": {"Landscapes", "Mountains", "Trees", "Forests"},
        "forbid": FIGURES | {"Interiors"},
    },
    "still_life": {
        "ko": "정물", "en": "Still Life",
        "queries": ["still life"],
        "tags": {"Still Life", "Fruit", "Food"},
        "forbid": FIGURES,
    },
    "animals": {
        "ko": "동물", "en": "Animals",
        "queries": ["animals", "dog", "cattle", "cat", "birds", "sheep"],
        "tags": {"Animals", "Dogs", "Cats", "Cows", "Sheep", "Birds", "Deer", "Bulls", "Goats", "Lions",
                 "Rabbits", "Hares", "Foxes", "Monkeys", "Parrots", "Ducks", "Chickens", "Roosters",
                 "Swans", "Peacocks", "Donkeys", "Oxen", "Pigs", "Hunting"},
        "forbid": FIGURES - {"Men"},
    },
    # Hand-picked by fetch_cats.py: the Met has few paintings where a cat is the subject,
    # so the list (and a crop around the cat) is fixed instead of searched.
    "cats": {
        "ko": "고양이", "en": "Cats",
        "curated": True,
    },
    "flowers": {
        "ko": "꽃", "en": "Flowers",
        "queries": ["flowers", "roses", "bouquet"],
        "tags": {"Flowers", "Roses", "Tulips", "Lilies", "Bouquets"},
        "forbid": RELIGIOUS | {"Portraits", "Self-portraits", "Infants"},
    },
    "seascape": {
        "ko": "바다", "en": "Seascapes",
        "queries": ["seascape", "ships", "boats", "coast"],
        "tags": {"Seascapes", "Ships", "Boats", "Sea", "Beaches", "Harbors", "Coastlines", "Waves"},
        "forbid": RELIGIOUS | {"Portraits"},
    },
    "cityscape": {
        "ko": "도시와 건축", "en": "Cities & Buildings",
        "queries": ["city view", "street", "architecture", "venice", "paris"],
        "tags": {"Cities", "Streets", "Buildings", "Architecture", "Bridges", "Churches", "Houses", "Canals", "Ruins"},
        "forbid": RELIGIOUS | {"Portraits", "Interiors"},
    },
    "interior": {
        "ko": "실내", "en": "Interiors",
        "queries": ["interior", "room"],
        "tags": {"Interiors"},
        "forbid": RELIGIOUS | {"Portraits"},
    },
    "horses": {
        "ko": "말", "en": "Horses",
        "queries": ["horse", "horses", "riding"],
        "tags": {"Horses", "Horse Riding"},
        "forbid": RELIGIOUS | {"Portraits"},
    },
    "mythology": {
        "ko": "신화와 성서", "en": "Myth & Scripture",
        "queries": ["mythology", "saint", "madonna", "angel"],
        "tags": {"Mythical Creatures", "Saints", "Angels", "Virgin Mary", "Madonna and Child",
                 "Christ", "Venus", "Cupid", "Apollo", "Diana", "Bacchus", "Satyrs", "Nymphs"},
    },
}

# Generic "why is this AI" hints used when ai/hints.json has no entry for an image.
DEFAULT_HINTS = {
    "portrait": {"ko": "눈동자의 반사, 귀와 머리카락 경계, 손가락을 살펴보세요.",
                 "en": "Check the eye reflections, the edge of ears and hair, and the fingers."},
    "landscape": {"ko": "나뭇가지와 지평선이 어색하게 녹아드는 곳을 찾아보세요.",
                  "en": "Look for branches and horizons that melt into each other."},
    "still_life": {"ko": "그림자 방향과 물체가 맞닿는 경계가 일관적인지 보세요.",
                   "en": "Check whether shadows and object edges stay consistent."},
    "animals": {"ko": "다리 개수, 발과 눈의 형태가 자연스러운지 보세요.",
                "en": "Count the legs and check the shape of paws and eyes."},
    "cats": {"ko": "수염과 눈동자, 발가락 개수, 털 무늬가 이어지는지 보세요.",
             "en": "Check the whiskers, the pupils, the toes and whether the fur pattern continues."},
    "flowers": {"ko": "꽃잎과 줄기가 이어지는 구조가 말이 되는지 보세요.",
                "en": "See whether petals and stems actually connect."},
    "seascape": {"ko": "돛대와 밧줄, 파도의 반복 무늬를 살펴보세요.",
                 "en": "Inspect masts, rigging and repeating wave patterns."},
    "cityscape": {"ko": "창문 간격과 원근선이 흐트러지는 곳을 찾아보세요.",
                  "en": "Look for window spacing and perspective lines that drift."},
    "interior": {"ko": "가구 다리, 창틀, 바닥 무늬의 원근을 확인하세요.",
                 "en": "Check furniture legs, window frames and floor perspective."},
    "horses": {"ko": "다리 관절과 고삐, 안장이 제대로 이어지는지 보세요.",
               "en": "Check the leg joints and whether reins and saddle connect."},
    "mythology": {"ko": "손가락, 옷 주름, 후광의 형태가 뭉개지지 않았는지 보세요.",
                  "en": "Check fingers, drapery folds and halos for smearing."},
}
