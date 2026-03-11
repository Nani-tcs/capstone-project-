import os
from flask import Flask, jsonify, request, render_template
from datetime import datetime

# Initialize Flask app
app = Flask(__name__)

# Application version (for frontend display)
APP_VERSION = "1.0.0"

# Initialize Firestore client
# This will automatically pick up credentials in Cloud Run environment
# For local development, ensure GOOGLE_APPLICATION_CREDENTIALS is set
try:
    from google.cloud import firestore
    db = firestore.Client()
    print("Firestore client initialized successfully.")
except Exception as e:
    print(f"Could not initialize Firestore client: {e}")
    db = None # Firestore will not be available

@app.route('/')
def index():
    """Serves the main frontend application."""
    return render_template('index.html', app_version=APP_VERSION)

@app.route('/health', methods=['GET'])
def health_check():
    """Health check endpoint for Cloud Run."""
    return jsonify({"status": "ok", "version": APP_VERSION}), 200

@app.route('/notes', methods=['GET'])
def get_notes():
    """Retrieves all notes from Firestore, with optional sorting."""
    if not db:
        return jsonify({"error": "Firestore not initialized"}), 500

    sort_order = request.args.get('sort_order', 'desc') # Default to descending
    
    notes_ref = db.collection('notes')
    query = notes_ref.order_by('timestamp', direction=firestore.Query.DESCENDING if sort_order == 'desc' else firestore.Query.ASCENDING)

    try:
        notes = []
        for doc in query.stream():
            note_data = doc.to_dict()
            note_data['id'] = doc.id # Include document ID
            notes.append(note_data)
        
        return jsonify(notes), 200
    except Exception as e:
        return jsonify({"error": str(e)}), 500

@app.route('/notes', methods=['POST'])
def create_note():
    """Creates a new note in Firestore."""
    if not db:
        return jsonify({"error": "Firestore not initialized"}), 500

    data = request.get_json()
    if not data or 'content' not in data:
        return jsonify({"error": "Note content is required"}), 400

    try:
        note_content = data['content']
        timestamp = datetime.now()
        note_data = {
            "content": note_content,
            "timestamp": timestamp
        }
        
        # Add a new document with a generated ID
        doc_ref = db.collection('notes').document()
        doc_ref.set(note_data)
        
        return jsonify({"message": "Note created successfully", "id": doc_ref.id, "note": note_data}), 201
    except Exception as e:
        return jsonify({"error": str(e)}), 500

if __name__ == '__main__':
    # When running locally, you might want to set GOOGLE_APPLICATION_CREDENTIALS
    # For Cloud Run, this will be handled automatically by the environment.
    # from google.cloud import firestore
    # db = firestore.Client()
    # For local testing without Firestore, you can comment out the above and uncomment below:
    # db = None # Simulate Firestore not being available

    # Running in a development server
    app.run(debug=True, host='0.0.0.0', port=int(os.environ.get('PORT', 8080)))
