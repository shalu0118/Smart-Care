class UserModel {
  final int id;
  final String name;
  final String email;
  final int age;
  final double? height;
  final double? weight;
  final String? allergies;
  final String? existingConditions;
  final String? currentMedications;

  UserModel({
    required this.id,
    required this.name,
    required this.email,
    required this.age,
    this.height,
    this.weight,
    this.allergies,
    this.existingConditions,
    this.currentMedications,
  });

  factory UserModel.fromJson(Map<String, dynamic> json) {
    return UserModel(
      id: json["id"],
      name: json["name"],
      email: json["email"],
      age: json["age"],
      height: (json["height"] as num?)?.toDouble(),
      weight: (json["weight"] as num?)?.toDouble(),
      allergies: json["allergies"],
      existingConditions: json["existing_conditions"],
      currentMedications: json["current_medications"],
    );
  }

  /// The same keys fromJson reads. Used to keep a copy of the user on the phone.
  Map<String, dynamic> toJson() => {
    "id": id,
    "name": name,
    "email": email,
    "age": age,
    "height": height,
    "weight": weight,
    "allergies": allergies,
    "existing_conditions": existingConditions,
    "current_medications": currentMedications,
  };
}
