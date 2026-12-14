class MenuResponseModel {
    Data? data;

    MenuResponseModel({this.data});

    MenuResponseModel.fromJson(Map<String, dynamic> json) {
        data = json['data'] != null
            ? Data.fromJson(json['data'] as Map<String, dynamic>)
            : null;
    }

    Map<String, dynamic> toJson() {
        final Map<String, dynamic> map = <String, dynamic>{};
        if (data != null) {
            map['data'] = data!.toJson();
        }
        return map;
    }
}

class Data {
    Restaurant? restaurant;
    String? menuVersion;
    List<Categories>? categories;

    Data({this.restaurant, this.menuVersion, this.categories});

    Data.fromJson(Map<String, dynamic> json) {
        restaurant = json['restaurant'] != null
            ? Restaurant.fromJson(json['restaurant'] as Map<String, dynamic>)
            : null;
        menuVersion = json['menu_version'] as String?;
        if (json['categories'] != null) {
            categories = <Categories>[];
            for (final v in (json['categories'] as List<dynamic>)) {
                categories!.add(Categories.fromJson(v as Map<String, dynamic>));
            }
        }
    }

    Map<String, dynamic> toJson() {
        final Map<String, dynamic> map = <String, dynamic>{};
        if (restaurant != null) {
            map['restaurant'] = restaurant!.toJson();
        }
        map['menu_version'] = menuVersion;
        if (categories != null) {
            map['categories'] = categories!.map((v) => v.toJson()).toList();
        }
        return map;
    }
}

class Restaurant {
    int? id;
    String? slug;
    String? name;
    String? city;
    String? logo;
    String? cover;
    String? currency;
    bool? isOpen;
    bool? deliveryEnabled;
    bool? pickupEnabled;
    int? deliveryFee;
    int? minOrder;
    int? priceLevel;
    double? distanceKm;
    Rating? rating;

    Restaurant({
        this.id,
        this.slug,
        this.name,
        this.city,
        this.logo,
        this.cover,
        this.currency,
        this.isOpen,
        this.deliveryEnabled,
        this.pickupEnabled,
        this.deliveryFee,
        this.minOrder,
        this.priceLevel,
        this.distanceKm,
        this.rating,
    });

    Restaurant.fromJson(Map<String, dynamic> json) {
        id = (json['id'] as num?)?.toInt();
        slug = json['slug'] as String?;
        name = json['name'] as String?;
        city = json['city'] as String?;
        logo = json['logo'] as String?;
        cover = json['cover'] as String?;
        currency = json['currency'] as String?;
        isOpen = json['is_open'] as bool?;
        deliveryEnabled = json['delivery_enabled'] as bool?;
        pickupEnabled = json['pickup_enabled'] as bool?;
        deliveryFee = (json['delivery_fee'] as num?)?.toInt();
        minOrder = (json['min_order'] as num?)?.toInt();
        priceLevel = (json['price_level'] as num?)?.toInt();
        distanceKm = (json['distance_km'] as num?)?.toDouble();
        rating = json['rating'] != null
            ? Rating.fromJson(json['rating'] as Map<String, dynamic>)
            : null;
    }

    Map<String, dynamic> toJson() {
        final Map<String, dynamic> map = <String, dynamic>{};
        map['id'] = id;
        map['slug'] = slug;
        map['name'] = name;
        map['city'] = city;
        map['logo'] = logo;
        map['cover'] = cover;
        map['currency'] = currency;
        map['is_open'] = isOpen;
        map['delivery_enabled'] = deliveryEnabled;
        map['pickup_enabled'] = pickupEnabled;
        map['delivery_fee'] = deliveryFee;
        map['min_order'] = minOrder;
        map['price_level'] = priceLevel;
        map['distance_km'] = distanceKm;
        if (rating != null) {
            map['rating'] = rating!.toJson();
        }
        return map;
    }
}

class Rating {
    double? avg;
    int? count;

    Rating({this.avg, this.count});

    Rating.fromJson(Map<String, dynamic> json) {
        avg = (json['avg'] as num?)?.toDouble();
        count = (json['count'] as num?)?.toInt();
    }

    Map<String, dynamic> toJson() {
        final Map<String, dynamic> map = <String, dynamic>{};
        map['avg'] = avg;
        map['count'] = count;
        return map;
    }
}

class Categories {
    int? id;
    String? name;
    String? image;
    List<Items>? items;

    Categories({this.id, this.name, this.image, this.items});

    Categories.fromJson(Map<String, dynamic> json) {
        id = (json['id'] as num?)?.toInt();
        name = json['name'] as String?;
        image = json['image'] as String?;
        if (json['items'] != null) {
            items = <Items>[];
            for (final v in (json['items'] as List<dynamic>)) {
                items!.add(Items.fromJson(v as Map<String, dynamic>));
            }
        }
    }

    Map<String, dynamic> toJson() {
        final Map<String, dynamic> map = <String, dynamic>{};
        map['id'] = id;
        map['name'] = name;
        map['image'] = image;
        if (items != null) {
            map['items'] = items!.map((v) => v.toJson()).toList();
        }
        return map;
    }
}

class Items {
    int? id;
    String? name;
    String? description;
    int? price;
    String? image;
    bool? isDeal;
    bool? popular;

    Items({
        this.id,
        this.name,
        this.description,
        this.price,
        this.image,
        this.isDeal,
        this.popular,
    });

    Items.fromJson(Map<String, dynamic> json) {
        id = (json['id'] as num?)?.toInt();
        name = json['name'] as String?;

        final rawDesc = (json['description'] as String?)?.trim();
        description = (rawDesc == null || rawDesc.isEmpty || rawDesc == 'Â')
            ? null
            : rawDesc;

        price = (json['price'] as num?)?.toInt();

        final rawImage = json['image'] as String?;
        image = (rawImage != null && rawImage.startsWith('http://localhost'))
            ? null
            : rawImage;

        isDeal = json['is_deal'] as bool?;
        popular = json['popular'] as bool?;
    }

    Map<String, dynamic> toJson() {
        final Map<String, dynamic> map = <String, dynamic>{};
        map['id'] = id;
        map['name'] = name;
        map['description'] = description;
        map['price'] = price;
        map['image'] = image;
        map['is_deal'] = isDeal;
        map['popular'] = popular;
        return map;
    }
}