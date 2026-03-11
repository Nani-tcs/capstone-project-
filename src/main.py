from flask import Flask, jsonify, render_template, request
from google.cloud import firestore

import datetime
import os

app = Flask(__name__)
db = firestore.Client()
VERSION = "1.0.0"

@app.route("/")
def home():
    return render_template("index.html", version=VERSION)

@app.route("/health")
def health():
    return "OK", 200

@app.route("/notes", methods=["GET"])
def get_notes():
    notes_ref = db.collection("notes")
    notes = []
    for doc in notes_ref.stream():
        note = doc.to_dict()
        note["id"] = doc.id
        notes.append(note)
    return jsonify(notes)

@app.route("/notes", methods=["POST"])
def create_note():
    data = request.get_json()
    if not data or "note" not in data:
        return "Invalid request", 400
    
    note_ref = db.collection("notes").document()
    note_ref.set({
        "timestamp": datetime.datetime.now(tz=datetime.timezone.utc),
        "note": data["note"]
    })
    return "Note created", 201

if __name__ == "__main__":
    app.run(debug=True, host="0.0.0.0", port=int(os.environ.get("PORT", 8080)))
